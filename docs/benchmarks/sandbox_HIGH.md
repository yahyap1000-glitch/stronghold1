# Performance report - The Strongest Fortress

Device: GenericDevice | OS: Linux | CPU: Intel(R) Xeon(R) Processor @ 2.30GHz (2 cores) | GPU: llvmpipe (LLVM 20.1.2, 256 bits) | Renderer: gl_compatibility | Godot 4.4.1-stable (official)

| Scenario | Profile | Avg FPS | 1% low | p95 frame ms | Frames >33ms | Static RAM MB | Tex MB | CPU % of device | Load ms | Sim ms/frame | Draw-build ms/frame | Draw calls | Stable | Verdict |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 100 soldiers (2 x 50) | HIGH | 55.8 | 36.8 | 20.4 | 0.0% | 32 | 10 | 86 | 6 | 0.56 | 0.52 | 133 | yes | near 60 (not claimed) |
| 200 soldiers (2 x 100) | HIGH | 54.5 | 39.4 | 19.7 | 0.0% | 33 | 10 | 86 | 6 | 1.03 | 0.70 | 149 | yes | near 60 (not claimed) |
| 400 soldiers (2 x 200) | HIGH | 45.7 | 34.5 | 25.0 | 0.0% | 33 | 10 | 83 | 7 | 1.87 | 1.10 | 142 | yes | playable, below 60 |
| 600 soldiers (3 x 200) | HIGH | 40.7 | 27.5 | 29.2 | 0.8% | 33 | 10 | 81 | 8 | 2.86 | 1.50 | 153 | yes | playable, below 60 |

