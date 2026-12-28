These twelve logs are the output of a clean-checkout run of `reproduce.sh pinned4` (2026-12-28), not the developers' original run: the original pinned4 run did not keep per-step logs.
They were checked against the claims of the pinned4 baseline document before they were recorded: nine of nine chains `full_acceptance: ACCEPTED`, three update packages accepted offline, three provider writes;
subnet and instance recovery with one provider write each; boot-volume controls (one positive, one size drift, eight negatives without a size); `kind-negative` 17 of 17; lifecycle 14 of 14; adoption lifecycle 11 of 11.
A second run (see the baseline document) compared EQUAL to them.
