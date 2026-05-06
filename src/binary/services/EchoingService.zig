const seiz = @import("siez");
const std = @import("std");

const HttpRequest = seiz.request.Request;
const HttpResponse = seiz.response.Response;
const HttpError = seiz.err.Error;
const Allocator = std.mem.Allocator;
const ServiceInterface = HttpService(anyerror);
const Self = @This();

fn HttpService(comptime Error: type) type {
    return seiz.server.HttpService(Error);
}


interface: ServiceInterface,

// /echo/:str
fn callImpl(ptr: *ServiceInterface, req: *HttpRequest, io: std.Io, allocator: Allocator) anyerror!HttpResponse {
    const self: *Self = @fieldParentPtr("interface", ptr);

    const params = req.params.get("str") orelse {
        return HttpResponse.internalServerError(allocator);
    };

    _ = .{ req, io, self };

    return HttpResponse.text(allocator, params);
}

pub fn init() Self {
    return .{
        .interface = .{
            .vtable = &ServiceInterface.VTable{
                .callFn = callImpl,
            },
        }
    };
}
