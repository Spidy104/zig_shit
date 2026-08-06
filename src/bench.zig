const std = @import("std");
const Io = std.Io;
const fft = @import("fft.zig");
const Complex = fft.Complex;

const sizes = [_]usize{ 1024, 4096, 16384, 65536, 262144, 1048576 };
const reps = 5;

pub fn main(init: std.process.Init) !void {
    const allocator = std.heap.smp_allocator;
    const io = init.io;

    var stdout_buf: [1024]u8 = undefined;
    var stdout_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buf);
    const stdout = &stdout_writer.interface;

    var prng = std.Random.DefaultPrng.init(0);
    const random = prng.random();

    try stdout.print("{s:>10}  {s:>12}  {s:>12}  {s:>12}\n", .{
        "N",
        "one-shot",
        "reused plan",
        "plan ns/sample",
    });

    for (sizes) |n| {
        const one_shot_buf = try allocator.alloc(Complex, n);
        defer allocator.free(one_shot_buf);
        const planned_buf = try allocator.alloc(Complex, n);
        defer allocator.free(planned_buf);
        for (one_shot_buf, planned_buf) |*one_shot_value, *planned_value| {
            const value = Complex.init(random.float(f64) * 2 - 1, random.float(f64) * 2 - 1);
            one_shot_value.* = value;
            planned_value.* = value;
        }

        var plan = try fft.Plan.init(allocator, n);
        defer plan.deinit(allocator);

        var one_shot_ns: f64 = std.math.inf(f64);
        var planned_ns: f64 = std.math.inf(f64);
        var rep: usize = 0;
        while (rep < reps) : (rep += 1) {
            if (rep % 2 == 0) {
                one_shot_ns = @min(one_shot_ns, try timeOneShot(io, allocator, one_shot_buf));
                planned_ns = @min(planned_ns, try timePlanned(io, plan, planned_buf));
            } else {
                planned_ns = @min(planned_ns, try timePlanned(io, plan, planned_buf));
                one_shot_ns = @min(one_shot_ns, try timeOneShot(io, allocator, one_shot_buf));
            }
        }

        try stdout.print("{d:>10}  {d:>9.3}ms  {d:>9.3}ms  {d:>10.2}ns\n", .{
            n,
            one_shot_ns / 1_000_000.0,
            planned_ns / 1_000_000.0,
            planned_ns / @as(f64, @floatFromInt(n)),
        });
    }

    try stdout.flush();
}

fn timeOneShot(io: Io, allocator: std.mem.Allocator, buf: []Complex) !f64 {
    const start = Io.Clock.awake.now(io);
    try fft.fft(allocator, buf);
    return @floatFromInt(start.durationTo(Io.Clock.awake.now(io)).toNanoseconds());
}

fn timePlanned(io: Io, plan: fft.Plan, buf: []Complex) !f64 {
    const start = Io.Clock.awake.now(io);
    try plan.fft(buf);
    return @floatFromInt(start.durationTo(Io.Clock.awake.now(io)).toNanoseconds());
}
