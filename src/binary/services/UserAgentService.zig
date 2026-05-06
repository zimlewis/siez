const seiz = @import("siez");
const std = @import("std");

const HttpRequest = seiz.request.Request;
const HttpResponse = seiz.response.Response;
const HttpError = seiz.err.Error;
const Allocator = std.mem.Allocator;


fn HttpService(comptime Error: type) type {
    return seiz.server.HttpService(Error);
}

const Self = @This();
const ServiceInterface = HttpService(anyerror);

interface: ServiceInterface,

fn callImpl(ptr: *ServiceInterface, req: *HttpRequest, io: std.Io, allocator: Allocator) HttpError!HttpResponse {
    const self: *Self = @fieldParentPtr("interface", ptr);
    // var iter = req.params.keyIterator();
    // while (iter.next()) |k| {
    //     const key = k.*;
    //     std.debug.print("{s}: {s}\n", .{ key, req.params.get(key) orelse "" });
    // }
    _ = .{ io, req, self };

    const user_agent = req.header.get("User-Agent") orelse {
        return HttpResponse.testResponse(allocator) catch {
            return HttpError.TestError;
        };
    };

    // std.debug.print("{s}", .{ req.body });
    return HttpResponse.text(allocator, user_agent) catch {
        return HttpError.TestError;
    };
}

pub fn init() Self {
    return .{
        .interface = .{
            .vtable = &ServiceInterface.VTable{
                .callFn = callImpl,
            },
        },
    };
}
