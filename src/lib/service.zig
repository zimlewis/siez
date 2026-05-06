pub const Logger = @import("services/Logger.zig");

pub const static = @import("services/static.zig");
pub const routers = @import("services/router.zig");

const std = @import("std");
const seiz = @import("lib");

const HttpRequest = seiz.request.Request;
const HttpResponse = seiz.response.Response;
const HttpError = seiz.err.Error;
const Allocator = std.mem.Allocator;

fn HttpService(comptime Error: type) type {
    return seiz.server.HttpService(Error);
}

/// The Service interface, which is a generic interface for handling requests and responses.
/// This is inspired by the tower::Service trait in rust although it doesn' support load ballancing yet, 
/// you can read about it in the [doc](https://docs.rs/tower/latest/tower/trait.Service.html) or the [Inventing the Service trait blog](https://tokio.rs/blog/2021-05-14-inventing-the-service-trait)
pub fn Service(comptime Request: type, comptime Response: type, comptime Error: type) type {
    return struct {
        const Self = @This();
        pub const VTable = struct {
            callFn: *const fn (ptr: *Self, req: *Request, io: std.Io, allocator: Allocator) Error!Response,
        };

        vtable: *const VTable,

        pub fn call(self: *Self, req: *Request, io: std.Io, allocator: Allocator) Error!Response {
            return self.vtable.callFn(self, req, io, allocator);
        }
    };
}

/// A simple service that mimics the behavior of a service that takes some time to process the request,
/// mainly used for testing the behavior of the server when handling long-running requests, 
/// such as timeouts and concurrent requests.
pub const WaitingService = struct {
    const ServiceInterface = HttpService(anyerror);

    interface: ServiceInterface,
    wait: i64,

    fn callImpl(ptr: *ServiceInterface, req: *HttpRequest, io: std.Io, allocator: Allocator) anyerror!HttpResponse {
        const self: *WaitingService = @fieldParentPtr("interface", ptr);
        _ = .{ req };
        // Mimic io blocking:
        io.sleep(.fromSeconds(self.wait), .awake) catch return HttpError.TestError;
        return HttpResponse.ok(allocator);
    }

    pub fn init(v: i64) WaitingService {
        return .{
            .wait = v,
            .interface = .{
                .vtable = &ServiceInterface.VTable{
                    .callFn = callImpl,
                },
            },
        };
    }
};
