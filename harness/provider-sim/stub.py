"""A synthetic stand-in for the OCI core services endpoint, for the isolated demonstration network only.

It keeps its world in /state/world.json (read at every request, so an outside change of the world is a drift) and appends one line per
request to /log/calls.jsonl. It decides nothing about CIC: it answers like a provider would, with the shapes the tested flows use.
GET .../<kind>?compartmentId=&displayName=   -> the list, filtered like a provider filters
GET .../<kind>/<id>                          -> the object (ETag), or 404
GET .../vnicAttachments?compartmentId=&instanceId=
GET .../subnets?compartmentId=&vcnId=         -> the subnets of a VCN (the dependents read of a VCN delete)
GET .../privateIps?subnetId=                  -> the private IPs allocated in a subnet (the dependents read of a subnet delete)
GET .../volumeAttachments?compartmentId=&instanceId=  -> the block volumes attached to an instance (the dependents read of an instance delete)
GET .../bootVolumeAttachments?compartmentId=&availabilityDomain=&instanceId=, GET .../bootVolumes/<id>   -> the boot volume of an instance
POST/PUT/DELETE on the kinds                 -> create (201), update with If-Match (200 / 412), delete (204)
"""
import hashlib, http.server, json, ssl, sys, threading, urllib.parse

KINDS = {"vcns": "vcn", "subnets": "subnet", "instances": "instance"}
LOCK = threading.Lock()


def load():
    with open("/state/world.json") as f:
        return json.load(f)


def save(w):
    with open("/state/world.json", "w") as f:
        json.dump(w, f, indent=1, sort_keys=True)


def etag(o):
    return hashlib.sha256(json.dumps(o, sort_keys=True).encode()).hexdigest()[:16]


class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def _log(self, status):
        with open("/log/calls.jsonl", "a") as f:
            f.write(json.dumps({"method": self.command, "path": self.path, "status": status}) + "\n")

    def _send(self, status, body=None, headers=None):
        raw = b"" if body is None else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(raw)))
        self.send_header("opc-request-id", "demo-r1")
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(raw)
        self._log(status)

    def _route(self):
        u = urllib.parse.urlparse(self.path)
        parts = [p for p in u.path.split("/") if p]  # 20160918, kind[, id]
        return parts, dict(urllib.parse.parse_qsl(u.query))

    def do_GET(self):
        with LOCK:
            parts, q = self._route()
            w = load()
            if len(parts) < 2:
                return self._send(404, {"code": "NotFound"})
            kind = parts[1]
            if kind == "vnicAttachments":
                items = [a for a in w.get("attachments", []) if a.get("instanceId") == q.get("instanceId") and a.get("compartmentId", q.get("compartmentId")) == q.get("compartmentId")]
                return self._send(200, items)
            if kind == "privateIps":
                items = [a for a in w.get("privateIps", []) if a.get("subnetId") == q.get("subnetId")]
                return self._send(200, items, {"opc-next-page": "page-2"} if w.get("privateIpsHaveNextPage") else None)
            if kind == "volumeAttachments":
                items = [a for a in w.get("volumeAttachments", []) if a.get("instanceId") == q.get("instanceId") and a.get("compartmentId") == q.get("compartmentId")]
                return self._send(200, items, {"opc-next-page": "page-2"} if w.get("volumeAttachmentsHaveNextPage") else None)
            if kind == "bootVolumeAttachments":
                items = [a for a in w.get("bootVolumeAttachments", []) if a.get("instanceId") == q.get("instanceId") and a.get("compartmentId") == q.get("compartmentId")
                         and a.get("availabilityDomain") == q.get("availabilityDomain")]
                # a world that says its list continues (a second page exists) answers with the paging header a provider uses
                return self._send(200, items, {"opc-next-page": "page-2"} if w.get("bootAttachmentsHaveNextPage") else None)
            if kind == "bootVolumes" and len(parts) == 3:
                for v in w.get("bootVolumes", []):
                    if v["id"] == parts[2]:
                        return self._send(200, v, {"etag": etag(v)})
                return self._send(404, {"code": "NotAuthorizedOrNotFound"})
            if kind not in KINDS:
                return self._send(404, {"code": "NotFound"})
            objs = w.get(kind, [])
            if len(parts) == 2:
                items = [o for o in objs if (not q.get("compartmentId") or o.get("compartmentId") == q["compartmentId"]) and (not q.get("displayName") or o.get("displayName") == q["displayName"])
                         and (not q.get("vcnId") or o.get("vcnId") == q["vcnId"])]
                return self._send(200, items, {"opc-next-page": "page-2"} if w.get(kind + "HaveNextPage") else None)
            for o in objs:
                if o["id"] == parts[2]:
                    return self._send(200, o, {"etag": etag(o)})
            return self._send(404, {"code": "NotAuthorizedOrNotFound"})

    def _body(self):
        n = int(self.headers.get("content-length") or 0)
        return json.loads(self.rfile.read(n) or b"{}")

    def do_POST(self):
        with LOCK:
            parts, _ = self._route()
            w = load()
            if len(parts) != 2 or parts[1] not in KINDS:
                self._body()
                return self._send(404, {"code": "NotFound"})
            body = self._body()
            kind = parts[1]
            new = dict(body)
            new["id"] = "ocid1.%s.oc1.eu-frankfurt-1.%s" % (KINDS[kind], hashlib.sha256(json.dumps(body, sort_keys=True).encode()).hexdigest()[:20])
            new["lifecycleState"] = "AVAILABLE" if kind != "instances" else "RUNNING"
            w.setdefault(kind, []).append(new)
            if kind == "instances" and new.get("subnetId"):
                # a launched instance has a primary VNIC attached in its subnet (the provider's own bookkeeping, as the provider keeps it)
                w.setdefault("attachments", []).append({"id": "ocid1.vnicattachment.oc1.eu-frankfurt-1.%s" % new["id"].split(".")[-1], "instanceId": new["id"],
                                                        "compartmentId": new.get("compartmentId"), "lifecycleState": "ATTACHED", "nicIndex": 0, "subnetId": new["subnetId"]})
                # and the private IP of that VNIC, allocated in the subnet (what ListPrivateIps by subnet shows)
                w.setdefault("privateIps", []).append({"id": "ocid1.privateip.oc1.eu-frankfurt-1.%s" % new["id"].split(".")[-1], "subnetId": new["subnetId"],
                                                       "compartmentId": new.get("compartmentId"), "isPrimary": True, "lifecycleState": "AVAILABLE"})
            if kind == "instances":
                # and its boot volume, attached (the provider's own bookkeeping: a size the request did not name is the provider's default)
                n = new["id"].split(".")[-1]
                vol = "ocid1.bootvolume.oc1.eu-frankfurt-1.%s" % n
                w.setdefault("bootVolumes", []).append({"id": vol, "compartmentId": new.get("compartmentId"), "sizeInGBs": 50, "lifecycleState": "AVAILABLE"})
                w.setdefault("bootVolumeAttachments", []).append({"id": "ocid1.instancebootvolumeattachment.oc1.eu-frankfurt-1.%s" % n, "instanceId": new["id"], "bootVolumeId": vol,
                                                                  "compartmentId": new.get("compartmentId"), "availabilityDomain": new.get("availabilityDomain"), "lifecycleState": "ATTACHED"})
            save(w)
            return self._send(201, new, {"etag": etag(new)})

    def do_PUT(self):
        with LOCK:
            parts, _ = self._route()
            w = load()
            body = self._body()
            if len(parts) != 3 or parts[1] not in KINDS:
                return self._send(404, {"code": "NotFound"})
            for o in w.get(parts[1], []):
                if o["id"] == parts[2]:
                    if self.headers.get("if-match") and self.headers["if-match"] != etag(o):
                        return self._send(412, {"code": "NoEtagMatch"})
                    o.update(body)
                    save(w)
                    return self._send(200, o, {"etag": etag(o)})
            return self._send(404, {"code": "NotAuthorizedOrNotFound"})

    def do_DELETE(self):
        with LOCK:
            parts, _ = self._route()
            w = load()
            if len(parts) != 3 or parts[1] not in KINDS:
                return self._send(404, {"code": "NotFound"})
            objs = w.get(parts[1], [])
            for o in objs:
                if o["id"] == parts[2]:
                    objs.remove(o)
                    if parts[1] == "instances":
                        w["attachments"] = [a for a in w.get("attachments", []) if a.get("instanceId") != o["id"]]
                        w["privateIps"] = [p for p in w.get("privateIps", []) if p["id"].split(".")[-1] != o["id"].split(".")[-1] or not p.get("isPrimary")]
                        gone = {a["bootVolumeId"] for a in w.get("bootVolumeAttachments", []) if a.get("instanceId") == o["id"]}
                        w["bootVolumeAttachments"] = [a for a in w.get("bootVolumeAttachments", []) if a.get("instanceId") != o["id"]]
                        w["bootVolumes"] = [v for v in w.get("bootVolumes", []) if v["id"] not in gone]
                    save(w)
                    return self._send(204)
            return self._send(404, {"code": "NotAuthorizedOrNotFound"})


s = http.server.ThreadingHTTPServer(("0.0.0.0", 443), H)
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
c.load_cert_chain("/stub/server.pem")
s.socket = c.wrap_socket(s.socket, server_side=True)
s.serve_forever()
