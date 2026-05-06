const std = @import("std");
const seiz = @import("lib");
const service = seiz.service;
const utils = seiz.utils;


/// Simple service that logs the request and response information, 
/// including the time taken to process the request. 
/// It wraps around another HttpService and logs the details of each request and response.
const Logger = @This();
const HttpRequest = seiz.request.Request;
const HttpResponse = seiz.response.Response;
const HttpError = seiz.err.Error;
const Allocator = std.mem.Allocator;
const InterfaceError = anyerror || LoggerError;
const ServiceInterface = HttpService(InterfaceError);
fn HttpService(comptime Error: type) type {
    return seiz.server.HttpService(Error);
}
pub const LoggerError = error {
    OutOfMemory
};



/// The interface that use to call the handler
///
/// You are not supposed to change this field by hand
interface: ServiceInterface,
/// The inner service that this logger wrap arround.
///
/// Unless you know what you are doing, 
/// you should not change this field by hand, 
/// use the init function instead
inner: *HttpService(anyerror),

fn callImpl(ptr: *ServiceInterface, req: *HttpRequest, io: std.Io, allocator: Allocator) InterfaceError!HttpResponse {
    const self: *Logger = @fieldParentPtr("interface", ptr);
    const req_time = std.Io.Clock.real.now(io);
    const rsp = try self.inner.call(req, io, allocator);
    const res_time = std.Io.Clock.real.now(io);
    const route: []const u8 = req.target;


    var time = utils.datetime.unixTimestampToUTC(@intCast(req_time.toMilliseconds()));
    const time_str = try time.toString(allocator);
    defer allocator.free(time_str);

    std.log.info("[SEIZ] {s} {s} {s} -> {d} {s}, completed in: {d} microseconds", .{
        time_str, req.method.toString(), route, rsp.code.code(), rsp.code.phrase(), res_time.toMicroseconds() - req_time.toMicroseconds(),
    });

    return rsp;
}

/// Initializes the Logger service with the given inner HttpService.
/// The inner service could be router, or an actual handler, as long as it implement HttpService
pub fn init(inner: *HttpService(anyerror)) Logger {
    return .{
        .inner = inner,
        .interface = .{
            .vtable = &ServiceInterface.VTable{
                .callFn = callImpl,
            },
        },
    };
}


