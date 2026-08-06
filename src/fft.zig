const std = @import("std");
const testing = std.testing;

pub const Complex = std.math.Complex(f64);

pub const Error = error{ NotPowerOfTwo, LengthMismatch } || std.mem.Allocator.Error;

pub const Plan = struct {
    twiddles: []Complex,
    len: usize,

    pub fn init(allocator: std.mem.Allocator, len: usize) Error!Plan {
        if (len > 1 and !std.math.isPowerOfTwo(len)) return error.NotPowerOfTwo;

        const twiddle_count = if (len >= 4) len / 4 else 0;
        const twiddles = try allocator.alloc(Complex, twiddle_count);

        const len_f: f64 = @floatFromInt(len);
        for (twiddles, 0..) |*t, k| {
            const theta = -2.0 * std.math.pi * @as(f64, @floatFromInt(k)) / len_f;
            t.* = Complex.init(@cos(theta), @sin(theta));
        }

        return .{ .twiddles = twiddles, .len = len };
    }

    pub fn deinit(plan: *Plan, allocator: std.mem.Allocator) void {
        allocator.free(plan.twiddles);
        plan.* = undefined;
    }

    pub fn fft(plan: Plan, buf: []Complex) error{LengthMismatch}!void {
        if (buf.len != plan.len) return error.LengthMismatch;
        transform(plan.twiddles, buf);
    }

    pub fn ifft(plan: Plan, buf: []Complex) error{LengthMismatch}!void {
        if (buf.len != plan.len) return error.LengthMismatch;
        if (buf.len <= 1) return;

        for (buf) |*c| c.* = c.conjugate();
        transform(plan.twiddles, buf);
        const scale = 1.0 / @as(f64, @floatFromInt(buf.len));
        for (buf) |*c| {
            const conj = c.conjugate();
            c.* = Complex.init(conj.re * scale, conj.im * scale);
        }
    }
};

pub fn fft(allocator: std.mem.Allocator, buf: []Complex) Error!void {
    var plan = try Plan.init(allocator, buf.len);
    defer plan.deinit(allocator);
    try plan.fft(buf);
}

pub fn ifft(allocator: std.mem.Allocator, buf: []Complex) Error!void {
    var plan = try Plan.init(allocator, buf.len);
    defer plan.deinit(allocator);
    try plan.ifft(buf);
}

fn transform(twiddles: []const Complex, buf: []Complex) void {
    const n = buf.len;
    if (n <= 1) return;

    bitReversePermute(buf);

    if (n == 2) {
        const a = buf[0];
        const b = buf[1];
        buf[0] = a.add(b);
        buf[1] = a.sub(b);
        return;
    }

    var start: usize = 0;
    while (start < n) : (start += 4) {
        const sum_01 = buf[start].add(buf[start + 1]);
        const diff_01 = buf[start].sub(buf[start + 1]);
        const sum_23 = buf[start + 2].add(buf[start + 3]);
        const diff_23 = buf[start + 2].sub(buf[start + 3]);
        const diff_23_rotated = Complex.init(diff_23.im, -diff_23.re);

        buf[start] = sum_01.add(sum_23);
        buf[start + 1] = diff_01.add(diff_23_rotated);
        buf[start + 2] = sum_01.sub(sum_23);
        buf[start + 3] = diff_01.sub(diff_23_rotated);
    }

    var len: usize = 8;
    while (len <= n) : (len *= 2) {
        const half = len / 2;
        const quarter = len / 4;
        const stride = n / len;
        start = 0;
        while (start < n) : (start += len) {
            applyUnitButterfly(buf, start, start + half);

            var j: usize = 1;
            while (j < quarter) : (j += 1) {
                applyButterfly(buf, start + j, start + j + half, twiddles[j * stride]);
            }

            applyQuarterTurnButterfly(buf, start + quarter, start + quarter + half);

            j = quarter + 1;
            while (j < half) : (j += 1) {
                const first_quarter = twiddles[j * stride - n / 4];
                const w = Complex.init(first_quarter.im, -first_quarter.re);
                applyButterfly(buf, start + j, start + j + half, w);
            }
        }
    }
}

inline fn applyUnitButterfly(buf: []Complex, upper: usize, lower: usize) void {
    const u = buf[upper];
    const v = buf[lower];
    buf[upper] = u.add(v);
    buf[lower] = u.sub(v);
}

inline fn applyQuarterTurnButterfly(buf: []Complex, upper: usize, lower: usize) void {
    const u = buf[upper];
    const lower_value = buf[lower];
    const v = Complex.init(lower_value.im, -lower_value.re);
    buf[upper] = u.add(v);
    buf[lower] = u.sub(v);
}

inline fn applyButterfly(buf: []Complex, upper: usize, lower: usize, w: Complex) void {
    const u = buf[upper];
    const lower_value = buf[lower];
    const v = Complex.init(
        @mulAdd(f64, lower_value.re, w.re, -lower_value.im * w.im),
        @mulAdd(f64, lower_value.re, w.im, lower_value.im * w.re),
    );
    buf[upper] = u.add(v);
    buf[lower] = u.sub(v);
}

fn bitReversePermute(buf: []Complex) void {
    const n = buf.len;
    var j: usize = 0;
    var i: usize = 1;
    while (i < n) : (i += 1) {
        var bit = n >> 1;
        while (j & bit != 0) : (bit >>= 1) {
            j ^= bit;
        }
        j ^= bit;
        if (i < j) std.mem.swap(Complex, &buf[i], &buf[j]);
    }
}

fn naiveDft(allocator: std.mem.Allocator, in: []const Complex) ![]Complex {
    const n = in.len;
    const out = try allocator.alloc(Complex, n);
    for (out, 0..) |*ok, k| {
        var sum = Complex.init(0, 0);
        for (in, 0..) |xj, j| {
            const theta = -2.0 * std.math.pi * @as(f64, @floatFromInt(k)) *
                @as(f64, @floatFromInt(j)) / @as(f64, @floatFromInt(n));
            sum = sum.add(xj.mul(Complex.init(@cos(theta), @sin(theta))));
        }
        ok.* = sum;
    }
    return out;
}

fn expectApproxEqComplex(expected: Complex, actual: Complex, tol: f64) !void {
    try testing.expectApproxEqAbs(expected.re, actual.re, tol);
    try testing.expectApproxEqAbs(expected.im, actual.im, tol);
}

test "Plan.init and deinit manage the independent twiddle quarter" {
    const allocator = testing.allocator;
    var plan = try Plan.init(allocator, 8);
    defer plan.deinit(allocator);

    try testing.expectEqual(@as(usize, 8), plan.len);
    try testing.expectEqual(@as(usize, 2), plan.twiddles.len);
    inline for (0..2) |k| {
        const theta = -2.0 * std.math.pi * @as(f64, k) / 8.0;
        try expectApproxEqComplex(
            Complex.init(@cos(theta), @sin(theta)),
            plan.twiddles[k],
            1e-15,
        );
    }
}

test "Plan.fft matches the naive DFT" {
    const allocator = testing.allocator;
    var buf = [_]Complex{
        Complex.init(0.25, -0.5),
        Complex.init(1.0, 0.0),
        Complex.init(-0.75, 0.25),
        Complex.init(0.0, 0.5),
        Complex.init(0.125, -0.25),
        Complex.init(-0.5, 0.0),
        Complex.init(0.75, 0.5),
        Complex.init(-0.25, -0.125),
    };
    const expected = try naiveDft(allocator, &buf);
    defer allocator.free(expected);

    var plan = try Plan.init(allocator, buf.len);
    defer plan.deinit(allocator);
    try plan.fft(&buf);

    for (buf, expected) |actual, exp| {
        try expectApproxEqComplex(exp, actual, 1e-9);
    }
}

test "Plan.ifft round-trips with a reused plan" {
    const allocator = testing.allocator;
    var buf = [_]Complex{
        Complex.init(1.0, 0.25),
        Complex.init(-0.5, 0.75),
        Complex.init(0.125, -1.0),
        Complex.init(0.0, 0.5),
    };
    const original = buf;

    var plan = try Plan.init(allocator, buf.len);
    defer plan.deinit(allocator);
    try plan.fft(&buf);
    try plan.ifft(&buf);

    for (buf, original) |actual, expected| {
        try expectApproxEqComplex(expected, actual, 1e-9);
    }
}

test "Plan transforms reject a different buffer length before mutation" {
    const allocator = testing.allocator;
    var plan = try Plan.init(allocator, 4);
    defer plan.deinit(allocator);

    var buf = [_]Complex{ Complex.init(1, 0), Complex.init(2, 0) };
    const original = buf;
    try testing.expectError(error.LengthMismatch, plan.fft(&buf));
    try testing.expectError(error.LengthMismatch, plan.ifft(&buf));
    try testing.expectEqualDeep(original, buf);
}

test "fft matches naive DFT for small N" {
    const allocator = testing.allocator;
    inline for (.{ 2, 4, 8, 16 }) |n| {
        var buf: [n]Complex = undefined;
        var prng = std.Random.DefaultPrng.init(42);
        const random = prng.random();
        for (&buf) |*c| c.* = Complex.init(random.float(f64) * 2 - 1, random.float(f64) * 2 - 1);

        const expected = try naiveDft(allocator, &buf);
        defer allocator.free(expected);

        try fft(allocator, &buf);

        for (buf, expected) |actual, exp| {
            try expectApproxEqComplex(exp, actual, 1e-9);
        }
    }
}

test "fft of pure sine peaks at the expected bin" {
    const allocator = testing.allocator;
    const n = 64;
    const bin = 5;
    var buf: [n]Complex = undefined;
    for (&buf, 0..) |*c, i| {
        const theta = 2.0 * std.math.pi * @as(f64, bin) * @as(f64, @floatFromInt(i)) / @as(f64, n);
        c.* = Complex.init(@sin(theta), 0);
    }

    try fft(allocator, &buf);

    var peak_bin: usize = 0;
    var peak_mag: f64 = 0;
    for (buf[0 .. n / 2], 0..) |c, k| {
        const mag = c.magnitude();
        if (mag > peak_mag) {
            peak_mag = mag;
            peak_bin = k;
        }
    }
    try testing.expectEqual(@as(usize, bin), peak_bin);
}

test "ifft(fft(x)) round-trips" {
    const allocator = testing.allocator;
    const n = 16;
    var buf: [n]Complex = undefined;
    var prng = std.Random.DefaultPrng.init(7);
    const random = prng.random();
    var original: [n]Complex = undefined;
    for (&buf, 0..) |*c, i| {
        c.* = Complex.init(random.float(f64) * 2 - 1, random.float(f64) * 2 - 1);
        original[i] = c.*;
    }

    try fft(allocator, &buf);
    try ifft(allocator, &buf);

    for (buf, original) |actual, exp| {
        try expectApproxEqComplex(exp, actual, 1e-9);
    }
}

test "fft rejects non-power-of-two length" {
    const allocator = testing.allocator;
    var buf: [3]Complex = undefined;
    try testing.expectError(error.NotPowerOfTwo, fft(allocator, &buf));
}

test "repeated FFT allocations are released" {
    const allocator = testing.allocator;
    var buf: [64]Complex = undefined;
    for (&buf, 0..) |*value, i| {
        value.* = Complex.init(@as(f64, @floatFromInt(i)) / buf.len, 0);
    }

    var iteration: usize = 0;
    while (iteration < 32) : (iteration += 1) {
        {
            var plan = try Plan.init(allocator, buf.len);
            defer plan.deinit(allocator);
            try plan.fft(&buf);
            try plan.ifft(&buf);
        }
        try fft(allocator, &buf);
        try ifft(allocator, &buf);
    }
}
