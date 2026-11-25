# Edge functions dependency pin (F21)

Both functions pin `npm:@supabase/supabase-js@2.119.2` exactly. `deno.lock` in this
directory records the resolved tree (9 npm packages) with integrity hashes.

Regenerate (metadata + types only, no code execution, no lifecycle scripts):

    cd supabase/functions
    deno cache --lock=deno.lock gold-ohlc-daily/index.ts push-alerts/index.ts

Verify (CI / local):

    cd supabase/functions
    deno check --lock=deno.lock --frozen gold-ohlc-daily/index.ts push-alerts/index.ts

Discovery caveat (verified 2026-11-25, deno 2.9.8): with no `deno.json` present, deno
does NOT auto-enforce this lockfile - the explicit `--lock=deno.lock` flag is required.
Integrity is verified at download time: a tampered hash is refused on a cold cache
(observed "Expected/Actual" integrity error) but a warm cache is trusted silently, so
CI verification should run on a fresh DENO_DIR.

Runtime caveat: these functions are deployed by pasting into the Supabase dashboard
editor (see push-alerts/bundle.py), which does not consume a lockfile. The lock pins
local/CI resolution and review integrity only; hosted-runtime resolution stays a
separate live gate.
