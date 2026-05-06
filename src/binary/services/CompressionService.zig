pub const CompressionError = error {};

const seiz = @import("siez");
const std = @import("std");

const HttpRequest = seiz.request.Request;
const HttpResponse = seiz.response.Response;
const HttpError = seiz.err.Error;
const Allocator = std.mem.Allocator;
const Self = @This();
const ServiceError = anyerror || CompressionError;
const ServiceInterface = HttpService(ServiceError);
fn HttpService(comptime Error: type) type {
    return seiz.server.HttpService(Error);
}


inner_service: *ServiceInterface,
interface: ServiceInterface,

fn callImpl(ptr: *ServiceInterface, req: *HttpRequest, io: std.Io, allocator: Allocator) ServiceError!HttpResponse {
    const self: *Self = @fieldParentPtr("interface", ptr);
    // var iter = req.params.keyIterator();
    // while (iter.next()) |k| {
    //     const key = k.*;
    //     std.debug.print("{s}: {s}\n", .{ key, req.params.get(key) orelse "" });
    // }

    var accept_encoding = try req.header.acceptEncoding(allocator, true);
    defer {
        for (accept_encoding.items) |v| {
            allocator.free(v);
        }
        accept_encoding.deinit(allocator);
    }

    var gzip: bool = false;
    for (accept_encoding.items) |v| {
        if (std.mem.eql(u8, v, "gzip")) {
            gzip = true;
            break;
        }
    }

    var rsp = self.inner_service.call(req, io, allocator) catch |e| {
        return e;
    };

    if (gzip) {
        try rsp.headers.put(
            try allocator.dupe(u8, "Content-Encoding"),
            try allocator.dupe(u8, "gzip"),
        );

        gzip_compress: {
            const body = rsp.body;
            if (body.len == 0) {
                break :gzip_compress;
            }
            var reader = std.Io.Reader.fixed(body);
            var writer = try std.Io.Writer.Allocating.initCapacity(allocator, 100);
            defer writer.deinit();

            var buffer: [std.compress.flate.max_window_len]u8 = undefined;
            @memset(&buffer, 0);

            var compressor = try std.compress.flate.Compress.init(&writer.writer, &buffer, .gzip, .level_9);
            _ = try reader.streamRemaining(&compressor.writer);
            try compressor.writer.flush();

            const new_body = writer.written();
            const new_length = new_body.len;

            try rsp.headers.setContentLength(new_length);

            rsp.body = try rsp.allocator.dupe(u8, new_body);
        }
    }


    // std.debug.print("{s}", .{ req.body });
    return rsp;
}

pub fn init(inner_service: *ServiceInterface) Self {
    return .{
        .inner_service = inner_service,
        .interface = .{
            .vtable = &ServiceInterface.VTable{
                .callFn = callImpl,
            },
        },
    };
}

