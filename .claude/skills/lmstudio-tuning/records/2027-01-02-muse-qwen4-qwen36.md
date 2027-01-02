# 2027-01-02: Muse Glimmer 1.5 and Qwen4 against Qwen 3.6

Run with `test-window.py windows/2027-01-02.json`, in two parts, 11:39 to 13:10 local. One model server at a time.
Mistral 5 Nano was left out: it needs 62 to 65 GB and Docker's VM holds 17.6 GiB on the Studio.

| Setup | Writes, tok/s | Short answer | New long prompt | Four at once | Facts of 34 / made up |
|---|---|---|---|---|---|
| Qwen 3.6, LM Studio engine 2.90.0, thinking off | 97 and 99 | 6.3 s | 39.5 s (42K tokens), 48.2 s (48K) | 18 s | 24.3 / 2.3 |
| Qwen4 6-bit, oMLX 0.8.9 + DFlash2, thinking off | 236 | 3.2 s | 23.4 s (48K) | 11.7 s | 29.7 / 1.0 |
| Muse Glimmer 1.5 oQ4e, oMLX 0.8.9 + drafter, low | 118 | 8.2 s | 139.8 s (44K) | 23.3 s | 30.7 / 1.7 |

Harder coding tasks in Claude Code, hidden checks passed (seconds). One run each, so a screen, not a verdict:

| Setup | gitignore, of 96 | cron, of 44 | stock, of 23 |
|---|---|---|---|
| Qwen 3.6, thinking off | 80 (231) | 26 (902, cut off at the limit) | 18 (128) |
| Qwen 3.6, earlier the same day on a busy Studio | 73 (173) | 40 (658) | 19 (136) |
| Qwen4, thinking off | 78 (247) | 42 (191) | 22 (207) |
| Qwen4, low | 96 (868) | 42 (437) | 22 (164) |
| Muse Glimmer 1.5, high | 96 (406) | 44 (374) | 23 (283) |
| Claude Haiku 5.5, two or more runs | 96 | 44 | 23 |

## What it says

- **Qwen 3.6 is slower than in December:** 98 tok/s against 155 to 162 on engine 2.83.0, same model and settings in the
  test. Measured twice, once on a quiet Studio. The engine change is the first suspect, not proven: 2.83.0 is still
  installed, so `lms runtime select` and one `compare-setup.sh` run would settle it.
- **Qwen4 on oMLX 0.8.9 with DFlash2** writes 236 tok/s against 132 in December (0.8.5, no drafter). Both changed at once.
  It also found fewer facts: 29.7 with 1.0 made up, against 31.3 with 0.3 in December. One scoring round each, so this
  may be noise; score it again before or right after a switch.
- **Low thinking helped Qwen4 on one task of three** (78 to 96 of 96) and took over twice as long overall.
- **Muse Glimmer 1.5 passed every check**, and reads a new long prompt six times slower than Qwen4.
- Qwen4 low and Muse differ by 3 checks of 163. With one run each that is no real difference.

## Decision

Open, for Omar. Recommended: Qwen4 on oMLX 0.8.9 as the everyday model, Muse for hard jobs where waiting is fine.
To switch: `setups/qwen-4.json` to the 0.8.9 path, the drafter in `~/.omlx/model_settings.json`, a background job and
health check so it survives a restart, then `current-setup.json`.

## Restore

The keeper's first two real runs both worked: the jobs, LM Studio and both kept models came back within a minute.
