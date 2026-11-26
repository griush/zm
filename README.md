<img src="https://raw.githubusercontent.com/griush/resources/f5f9659dd5c4d18d63ff9bc2e67b8feee874e482/logos/zm-dark.svg#gh-dark-mode-only" alt="zm Logo" width="400px">
<img src="https://raw.githubusercontent.com/griush/resources/f5f9659dd5c4d18d63ff9bc2e67b8feee874e482/logos/zm-light.svg#gh-light-mode-only" alt="zm Logo" width="400px">

# zm - Fast math library
zm is a Zig math library. It is fast and easy to use.

## Usage
> [!NOTE]
> This library is tracking Zig's master branch. Last tested with `0.18.0-dev.1298+4a0817482`.
> It may not compile with newer or older versions.

Run `zig fetch --save git+https://codeberg.org/grius/zm` on the directory of your `build.zig` and `build.zig.zon`.

Then in the `build.zig` add:
```zig
const zm = b.dependency("zm", .{
    .target = target,
    .optimize = optimize,
});
module.addImport("zm", zm.module("zm"));
```
Now, in your code, you can use:
```zig
const zm = @import("zm");
```

### Conventions
- **Matrices** are stored column-major (`data[col][row]`, so `data[3]` of a 4x4 is the translation column) and multiply column vectors on the right (`M * v`), so `T.mul(R).mul(S)` scales, then rotates, then translates. This is the layout GLSL, HLSL (SPIR-V), Slang and WGSL expect, so matrices upload to the GPU as-is. Use `fromRows` to write literals in reading order, and `at(row, col)` / `set(row, col, v)` for element access.
- **Handedness** only affects camera matrices: `lookAtRH/LH`, `perspectiveRH/LH`, `orthographicRH/LH`. Rotations, quaternions and `cross` use the same math in both systems, as in GLM and DirectXMath.
- **Depth range** is chosen per projection: `.minus_one_to_one` (OpenGL), `.zero_to_one` (Vulkan, Direct3D, Metal, WebGPU) or `.one_to_zero` (reversed-Z, recommended for depth precision). Pass `std.math.inf(T)` as `far` for an infinite far plane.
- **Euler angles** take an `EulerOrder` (all 12 sequences: 6 Tait-Bryan and 6 proper Euler) and an `EulerFrame` (`.intrinsic` or `.extrinsic`). Angles are in sequence order, so `angles.data[0]` is the first rotation. This matches SciPy's `Rotation.from_euler`.
- **Quaternions** are stored as `x, y, z, w` (glTF/GPU order); `init` takes `w` first.
- **Rotation axes** must be normalized. This is asserted in Debug and ReleaseSafe builds.

### Example
See the [demo](/examples/demo.zig), a tour of the whole library. Run it with `zig build demo`.

## Tests
Run `zig build test`. Every public function is covered, including every runtime branch.

## Benchmarks
Run `zig build benchmark` (always built with ReleaseFast). See [benchmarks](/test/benchmark.zig).
