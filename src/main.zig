const std = @import("std");
const c = @cImport({
    @cDefine("SDL_DISABLE_OLD_NAMES", {});
    @cInclude("SDL3/SDL.h");
    @cInclude("SDL3/SDL_revision.h");
    @cDefine("SDL_MAIN_HANDLED", {}); // we provide the entry point
    @cInclude("SDL3/SDL_main.h");
});

const format = c.SDL_AUDIO_F32;
const channels = 2;
const freq = 44100;
const bpm = 120.0;

const PitchClass = enum {
    c_flat,
    c,
    c_charp,
    d_flat,
    d,
    d_sharp,
    e_flat,
    e,
    e_sharp,
    f_flat,
    f,
    f_sharp,
    g_flat,
    g,
    g_sharp,
    a_flat,
    a,
    a_sharp,
    b_flat,
    b,
    b_sharp,
};

const Octave = enum {
    zero,
    one,
    two,
    three,
    four,
    five,
    six,
    seven,
    eight,
};

const Duration = enum {
    whole_note,
    half_note,
    quarter_note,
    eigth_note,
    sixteenth_note,
    dotted_whole_note,
    dotted_half_note,
    dotted_quarter_note,
    dotted_eigth_note,
    dotted_sixteenth_note,
};

const Note = struct {
    pitch_class: PitchClass,
    octave: Octave,
    duration: Duration,

    fn init(pitch_class: PitchClass, octave: Octave, duration: Duration) Note {
        return .{
            .pitch_class = pitch_class,
            .octave = octave,
            .duration = duration,
        };
    }
};

const NotePlayer = struct {
    notes: std.ArrayListUnmanaged(Note) = .{},

    fn deinit(self: *NotePlayer) void {
        self.notes.deinit(std.heap.c_allocator);
        self.* = undefined;
    }

    fn addNote(self: *NotePlayer, note: Note) !void {
        try self.notes.append(std.heap.c_allocator, note);
    }

    fn addNotes(self: *NotePlayer, notes: []const Note) !void {
        try self.notes.appendSlice(std.heap.c_allocator, notes);
    }

    fn play(self: *const NotePlayer, audio_stream: ?*c.SDL_AudioStream) !u32 {
        var samples: [4 * freq]f32 = undefined;
        var total_duration: f32 = 0.0;

        for (self.notes.items) |note| {
            const duration: f32 = switch (note.duration) {
                .whole_note => freq * 1.0 * 240.0 / bpm,
                .half_note => freq * 0.5 * 240.0 / bpm,
                .quarter_note => freq * 0.25 * 240.0 / bpm,
                .eigth_note => freq * 0.125 * 240.0 / bpm,
                .sixteenth_note => freq * 0.0625 * 240.0 / bpm,
                .dotted_whole_note => freq * 1.5 * 240.0 / bpm,
                .dotted_half_note => freq * 0.75 * 240.0 / bpm,
                .dotted_quarter_note => freq * 0.375 * 240.0 / bpm,
                .dotted_eigth_note => freq * 0.1875 * 240.0 / bpm,
                .dotted_sixteenth_note => freq * 0.09375 * 240.0 / bpm,
            };

            total_duration += duration / freq;

            const pitch = @as(f32, switch (note.pitch_class) {
                .c, .b_sharp => 261.63,
                .c_charp, .d_flat => 277.18,
                .d => 293.66,
                .d_sharp, .e_flat => 311.13,
                .e, .f_flat => 329.63,
                .f, .e_sharp => 349.23,
                .f_sharp, .g_flat => 369.99,
                .g => 392.00,
                .g_sharp, .a_flat => 415.30,
                .a => 440.00,
                .a_sharp, .b_flat => 466.16,
                .b, .c_flat => 493.88,
            }) * @as(f32, switch (note.octave) {
                .zero => 0.0625,
                .one => 0.125,
                .two => 0.25,
                .three => 0.5,
                .four => 1.0,
                .five => 2.0,
                .six => 4.0,
                .seven => 8.0,
                .eight => 16.0,
            });

            // attack
            for (0..1000) |i| {
                for (0..channels) |j| {
                    samples[i * channels + j] = @sin(std.math.tau * pitch * @as(f32, @floatFromInt(i)) / freq) * @as(f32, @floatFromInt(i)) / 1000.0;
                }
            }

            // decay

            // sustain
            for (1000..@as(usize, @intFromFloat(duration)) - 1000) |i| {
                for (0..channels) |j| {
                    samples[i * channels + j] = @sin(std.math.tau * pitch * @as(f32, @floatFromInt(i)) / freq);
                }
            }

            // release
            for (@as(usize, @intFromFloat(duration)) - 1000..@intFromFloat(duration)) |i| {
                for (0..channels) |j| {
                    samples[i * channels + j] = @sin(std.math.tau * pitch * @as(f32, @floatFromInt(i)) / freq) * (duration - @as(f32, @floatFromInt(i))) / 1000.0;
                }
            }

            const bytes = c.SDL_AUDIO_BYTESIZE(format) * channels * @as(c_int, @intFromFloat(duration));

            std.debug.print("", .{});

            if (!c.SDL_PutAudioStreamData(audio_stream, &samples, bytes)) {
                std.debug.print("Failed to put audio stream data: {s}\n", .{c.SDL_GetError()});
                return error.sdl;
            }
        }

        if (!c.SDL_FlushAudioStream(audio_stream)) {
            std.debug.print("Failed to flush audio stream: {s}\n", .{c.SDL_GetError()});
            return error.sdl;
        }

        return @intFromFloat(total_duration * 1000.0);
    }
};

pub fn main() !void {
    if (!c.SDL_Init(c.SDL_INIT_AUDIO)) {
        std.debug.print("Failed to initialize sdl: {s}\n", .{c.SDL_GetError()});
        return;
    }
    defer c.SDL_Quit();

    const audio_spec = c.SDL_AudioSpec{
        .format = format,
        .channels = channels,
        .freq = freq,
    };

    const audio_device = c.SDL_OpenAudioDevice(c.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, &audio_spec);
    if (audio_device == 0) {
        std.debug.print("Failed to open audio device: {s}\n", .{c.SDL_GetError()});
        return;
    }
    defer c.SDL_CloseAudioDevice(audio_device);

    const audio_stream = c.SDL_CreateAudioStream(&audio_spec, &audio_spec);
    if (audio_stream == null) {
        std.debug.print("Failed to create audio stream: {s}\n", .{c.SDL_GetError()});
        return;
    }
    defer c.SDL_DestroyAudioStream(audio_stream);

    if (!c.SDL_BindAudioStream(audio_device, audio_stream)) {
        std.debug.print("Failed to bind audio stream: {s}\n", .{c.SDL_GetError()});
        return;
    }

    var tongue: NotePlayer = .{};
    defer tongue.deinit();

    try tongue.addNotes(&.{
        .init(.d, .four, .eigth_note),
        .init(.e, .four, .eigth_note),
        .init(.f, .four, .eigth_note),
        .init(.g, .four, .eigth_note),
        .init(.e, .four, .quarter_note),
        .init(.c, .four, .eigth_note),
        .init(.d, .four, .quarter_note),
    });

    const duration = try tongue.play(audio_stream);

    if (!c.SDL_ResumeAudioDevice(audio_device)) {
        std.debug.print("Failed to resume audio device: {s}\n", .{c.SDL_GetError()});
        return;
    }

    c.SDL_Delay(duration);
}
