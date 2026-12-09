<img src="https://raw.githubusercontent.com/griush/resources/f5f9659dd5c4d18d63ff9bc2e67b8feee874e482/logos/zm-dark.svg#gh-dark-mode-only" alt="zm Logo" width="400px">
<img src="https://raw.githubusercontent.com/griush/resources/f5f9659dd5c4d18d63ff9bc2e67b8feee874e482/logos/zm-light.svg#gh-light-mode-only" alt="zm Logo" width="400px">

# zm - Fast math library
zm is a Zig math package, contains different math modules.

## Usage
> [!NOTE]
> `zm` tracks Zig's master branch. Last tested with `0.18.0-dev.1452+1261d08ff`.
> For compatibility versions, take a look at older branches for your version. These are not updated.

Run `zig fetch --save git+https://codeberg.org/grius/zm#0.6.0` on the directory of your `build.zig` and `build.zig.zon`.

Then in the `build.zig` add:
```zig
const zm = b.dependency("zm", .{
    .target = target,
    .optimize = optimize,
});
module.addImport("zlg", zm.module("zlg"));
```
Now, in your code, you can use:
```zig
const zlg = @import("zlg");
```

### Modules
- `zsl` - Scalar math functions.
- `zlg` - Fast, static, linear algebra.
- `zgm` - Geometry functions, depends on `zlg`.

### Example
See the [demo](/examples/demo.zig), a tour of the whole library. Run it with `zig build demo`.

## Tests
Run `zig build test`. Every public function is covered, including every runtime branch.

## Benchmarks
Run `zig build benchmark` (always built with ReleaseFast). See [benchmarks](/test/benchmark.zig).
