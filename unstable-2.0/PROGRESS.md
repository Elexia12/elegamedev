# Progress

## Start here (2026-12-21)
First playable version, on branch `unstable-2.0`. The whole job works, solo or online: walk, grab, unbolt, crane, winch,
valves, gate, flooding, leaning, sinking, driving off, results.

**No human has played it.** Automated checks cover the mechanics, not whether it's fun or feels right.

## For the owner to judge by playing
1. Do the walking wobble and the time it takes to get up feel funny or annoying?
2. Online: is the delay on your own movement acceptable? (See `ARCHITECTURE.md`.)
3. Is 14 minutes right? (`Station.minutes`)
4. Is one person with a cart over the causeway tense enough, or too easy?
5. Sounds are 1.0's, reused. Some new things (blaster, raft, crane) may want their own.

## Not done
- No reactor level, by request. No other levels, shop or progression.
- Tested online only on one PC, so never with real lag or packet loss.
- The menu is still 1.0's plain style.
- Labels, tool-tips and the job sheet are English only.

## Checks
`bash tests/run_all.sh`: 83 mechanics checks, a full 14½-minute run with four wandering bots, and a two-process network
session. The exported build was also run once as host and client.
