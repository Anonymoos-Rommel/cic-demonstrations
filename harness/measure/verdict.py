"""verdict.py <run.line> <response-out.json>: writes the answer of a recorded /set step and prints its HTTP status and the verdict object the module gave."""
import json
import re
import sys

line, out = sys.argv[1:3]
d = json.loads(open(line).read().replace("RESULT ", "", 1))
text = json.dumps(d["answer"])
open(out, "w").write(text)
print("HTTP", d["http"], re.findall(r'verdict_object": "(\w+)', text))
