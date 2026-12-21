# Performance report - The Strongest Fortress

Device: GenericDevice | OS: Linux | CPU: Intel(R) Xeon(R) Processor @ 2.30GHz (2 cores) | GPU: llvmpipe (LLVM 20.1.2, 256 bits) | Renderer: gl_compatibility | Godot 4.4.1-stable (official)

| Scenario | Profile | Avg FPS | 1% low | p95 frame ms | Frames >33ms | Static RAM MB | Tex MB | CPU % of device | Load ms | Sim ms/frame | Draw-build ms/frame | Draw calls | Stable | Verdict |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 100 soldiers (2 x 50) | PERFORMANCE | 60.0 | 50.5 | 16.7 | 0.0% | 32 | 9 | 76 | 4 | 0.56 | 0.23 | 29 | yes | 60 FPS achieved (measured) |
| 200 soldiers (2 x 100) | PERFORMANCE | 59.9 | 52.5 | 16.7 | 0.0% | 33 | 9 | 79 | 4 | 0.99 | 0.36 | 28 | yes | 60 FPS achieved (measured) |
| 400 soldiers (2 x 200) | PERFORMANCE | 55.3 | 40.9 | 19.6 | 0.0% | 33 | 9 | 85 | 5 | 1.84 | 0.62 | 29 | yes | near 60 (not claimed) |
| 600 soldiers (3 x 200) | PERFORMANCE | 52.2 | 38.1 | 20.8 | 0.0% | 33 | 9 | 82 | 5 | 2.70 | 0.82 | 31 | yes | near 60 (not claimed) |

