# Performance report - The Strongest Fortress

Device: GenericDevice | OS: Linux | CPU: Intel(R) Xeon(R) Processor @ 2.30GHz (2 cores) | GPU: llvmpipe (LLVM 20.1.2, 256 bits) | Renderer: gl_compatibility | Godot 4.4.1-stable (official)

| Scenario | Profile | Avg FPS | 1% low | p95 frame ms | Frames >33ms | Static RAM MB | Tex MB | CPU % of device | Load ms | Sim ms/frame | Draw-build ms/frame | Draw calls | Stable | Verdict |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 100 soldiers (2 x 50) | BALANCED | 60.0 | 49.0 | 16.7 | 0.0% | 32 | 10 | 82 | 5 | 0.55 | 0.37 | 77 | yes | 60 FPS achieved (measured) |
| 200 soldiers (2 x 100) | BALANCED | 54.8 | 37.5 | 20.8 | 0.0% | 33 | 10 | 85 | 5 | 1.01 | 0.57 | 78 | yes | near 60 (not claimed) |
| 400 soldiers (2 x 200) | BALANCED | 48.6 | 35.8 | 23.3 | 0.0% | 33 | 10 | 83 | 6 | 1.85 | 0.94 | 85 | yes | playable, below 60 |
| 600 soldiers (3 x 200) | BALANCED | 44.6 | 32.0 | 25.1 | 0.1% | 33 | 10 | 82 | 7 | 2.73 | 1.29 | 84 | yes | playable, below 60 |

