# Credits for the SOUND module

All shipped audio lives under `game/assets/sounds/`. The *Siste Buss* contributors created the music, sound design, text and rendered audio with the offline generators below. The new compositions, recordings and effects are released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The source data for stop names retains its own attribution below. No commercial recordings, soundfonts, game samples, operator jingles or recorded announcements are included.

## File inventory

Names in a row share its author, source and licence. The generators are in `tools/sound/`.

| Files | Source and use |
| --- | --- |
| `menu.ogg`, `drive.ogg`, `hurry.ogg`, `result.ogg`, `record.ogg` | *Snø på taket*, original score and synthesized performances by the *Siste Buss* contributors, CC0. `score.py` contains both melodies, the harmony, arrangements, instruments, stereo room and endings. |
| `motor0.wav`–`motor2.wav`, `load0.wav`–`load2.wav`, `horn0.wav`–`horn2.wav` | *Siste Buss* contributors, CC0. `motors.py` models firing pulses, resonating pipes, intake noise and horn reeds for Bussen, Minibussen and Leddbussen respectively. |
| `road.wav`, `tyre.wav`, `snow.wav`, `scrape.wav`, `traffic.wav`, `jet.wav`, `charge.wav`, `city.ogg`, `wind.ogg`, `crowd.ogg` | *Siste Buss* contributors, CC0. `effects.py` synthesizes continuous surfaces, passing cars, air, distant ships and crowd babble with filters and oscillators. |
| `pass.wav`, `express.wav`, `warning.wav`, `luggage.wav`, `sled.wav` | *Siste Buss* contributors, CC0. Ticket reader, express doors, warning chime, falling cases and sleigh bells from `effects.py`. |
| `bank.wav`, `brake.wav`, `door.wav`, `cheer.wav`, `cone.wav`, `ram.wav`, `crash.wav`, `flyby.wav`, `land.wav`, `ramp.wav`, `nisse.wav`, `boost.wav`, `coffee.wav` | *Siste Buss* contributors, CC0. `effects.py` builds these one-shots from resonant impacts, turbulent noise, glissandi and synthesized voices in a crowd. |
| `move.wav`, `back.wav`, `confirm.wav`, `recover.wav`, `beep.wav`, `go.wav`, `clock.wav`, `double.wav`, `bell.wav`, `coin.wav`, `streak.wav`, `blue.wav`, `orange.wav`, `pink.wav`, `perfect.wav`, `chain.wav` | *Siste Buss* contributors, CC0. `effects.py` plays short motifs on instruments from `score.py`. |
| `voice/stop00.ogg`–`voice/stop24.ogg`, `voice/index.json` | Stop names from [Entur](https://developer.entur.org/) via `game/data/route.json`, [NLOD 2.0](https://data.norge.no/nlod/en/2.0). *Siste Buss* contributors, CC0 for the synthetic PA performances. `voices.py` expands the road number, adjusts pronunciation, limits the band to 380–3900 Hz and adds an early reflection. The index pairs each recording with the original name. |
| `voice/wait0.ogg`, `voice/wait1.ogg`, `voice/thanks0.ogg`, `voice/thanks1.ogg`, `voice/miss0.ogg`, `voice/miss1.ogg`, `voice/ouch0.ogg`, `voice/ouch1.ogg`, `voice/fly.ogg`, `voice/slide.ogg`, `voice/santa.ogg` | *Siste Buss* contributors, CC0. Original short lines synthesized by `voices.py`, with speed and pitch changes for each character. |

## Voice model used during generation

All 36 speech clips use [no_NO-talesyntese-medium](https://huggingface.co/rhasspy/piper-voices/blob/58a8b9408e89ae616f72cdef2df05ebce43aa58d/no/no_NO/talesyntese/medium/MODEL_CARD), published by Michael Hansen / Rhasspy in the [Piper voices repository](https://huggingface.co/rhasspy/piper-voices) (MIT). The model card identifies the [Norwegian NST speech synthesis corpus](https://www.nb.no/sprakbanken/en/resource-catalogue/oai-nb-no-sbr-15/) from the National Library of Norway and the Flemish `rdh` base as CC0. The pinned version matters because older versions used a different base.

`tools/build_sounds.py` uses [Piper](https://github.com/OHF-Voice/piper1-gpl) and ONNX Runtime locally and verifies the model and configuration with SHA-256 before loading. Only rendered clips ship with the game. Pronunciation hints target Bokmål. A local speaker should check the place names before the event.
