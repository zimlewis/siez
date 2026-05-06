const std = @import("std");
const seiz = @import("lib");
const service = seiz.service;
const response = seiz.response;

const Allocator = std.mem.Allocator;
const HttpError = seiz.err.Error;
const HttpRequest = seiz.request.Request;
const HttpResponse = seiz.response.Response;
const Service = service.Service;
const Socket = std.Io.net.Socket;
const Protocol = std.Io.net.Protocol;

pub const HttpHeader = @import("header.zig");
pub fn HttpService(comptime Error: type) type {
    return Service(HttpRequest, HttpResponse, Error);
}

/// The HTTP version of the request, currently only support HTTP/1.0 and HTTP/1.1
pub const Version = enum {
    @"HTTP/1.0",
    @"HTTP/1.1",

    pub fn toString(self: Version) []const u8 {
        switch (self) {
            .@"HTTP/1.0" => return "HTTP/1.0",
            .@"HTTP/1.1" => return "HTTP/1.1",
        }
    }

    pub fn fromString(s: []const u8) ?Version {
        if (std.ascii.eqlIgnoreCase(s, "HTTP/1.0")) {
            return Version.@"HTTP/1.0";
        }
        else if (std.ascii.eqlIgnoreCase(s, "HTTP/1.1")) {
            return Version.@"HTTP/1.1";
        }
        
        return null;
    }
};

/// The HTTP method of the request, 
/// currently support GET, HEAD, POST, PUT, DELETE, PATCH, OPTIONS, TRACE and CONNECT
pub const Method = enum {
    GET,
    HEAD,
    POST,
    PUT,
    DELETE,
    PATCH,
    OPTIONS,
    TRACE,
    CONNECT,

    pub fn toString(self: Method) []const u8 {
        return switch (self) {
            .GET => "GET",
            .HEAD => "HEAD",
            .POST => "POST",
            .PUT => "PUT",
            .DELETE => "DELETE",
            .PATCH => "PATCH",
            .OPTIONS => "OPTIONs",
            .TRACE => "TRACE",
            .CONNECT => "CONNECT",
        };
    }

    pub fn fromString(s: []const u8) ?Method {
        if (std.ascii.eqlIgnoreCase(s, "GET")) {
            return Method.GET;
        }
        else if (std.ascii.eqlIgnoreCase(s, "HEAD")) {
            return Method.HEAD;
        }
        else if (std.ascii.eqlIgnoreCase(s, "POST")) {
            return Method.POST;
        }
        else if (std.ascii.eqlIgnoreCase(s, "PUT")) {
            return Method.PUT;
        }
        else if (std.ascii.eqlIgnoreCase(s, "DELETE")) {
            return Method.DELETE;
        }
        else if (std.ascii.eqlIgnoreCase(s, "PATCH")) {
            return Method.PATCH;
        }
        else if (std.ascii.eqlIgnoreCase(s, "OPTIONS")) {
            return Method.OPTIONS;
        }
        else if (std.ascii.eqlIgnoreCase(s, "TRACE")) {
            return Method.TRACE;
        }
        else if (std.ascii.eqlIgnoreCase(s, "CONNECT")) {
            return Method.CONNECT;
        }

        return null;
    }
};


/// The server struct that serve its service.
/// You can call the init function or create it yourself.
///
/// Example:
/// ```zig
///
///    const io = init.io;
///    // or
///    // var threaded: std.Io.Threaded = .init(allocator, .{});
///    // defer threaded.deinit();
///    // const io = threaded.io();
///
///    var example: seiz.service.ExampleService = seiz.service.ExampleService.init(10);
///    const example_service = &example.interface;
///
///    var wait: seiz.service.WaitingService = seiz.service.WaitingService.init(5);
///    const wait_service = &wait.interface;
///
///    var top_service = seiz.service.ExampleService.init(0);
///
///    var top_router = Router.init(allocator); defer top_router.deinit();
///    var a_router = Router.init(allocator); defer a_router.deinit();
///    var b_router = Router.init(allocator); defer b_router.deinit();
///
///    try top_router.addMethod(Method.GET, &top_service.interface); // serve '/' GET
///    try top_router.addChildRoute("a", &a_router.interface); // add '/a' to the top router
///    try top_router.addChildRoute("b", &b_router.interface); // add '/b' to the top router
///
///    try a_router.methods.put(Method.GET, example_service); // serve '/a' GET
///    try b_router.methods.put(Method.GET, wait_service); // serve '/b' GET
///
///    // should avoid, this will add the example service which does not have
///    // inner router and will handle every request to '/a/k' and its sub routes,
///    // regardless of the method.
///    // var another = seiz.service.ExampleService.init(3);
///    // try a_router.addChildRoute("k", &another.interface);
///    // correct way:
///    var a_k_router = Router.init(allocator); defer a_k_router.deinit();
///    try a_k_router.methods.put(Method.GET, example_service); // serve '/a/k' GET
///    try a_router.addChildRoute("k", &a_k_router.interface);
///
///    // Using dynamic route, this will match any route like '/a/*', 
///    // and the matched part will be stored in the request's params map, 
///    // and you can use it in the service to handle the request.
///    var dynamic_router = Router.init(allocator); defer dynamic_router.deinit();
///    try dynamic_router.methods.put(Method.GET, example_service); // serve '/a/*' GET
///    try a_router.addChildRoute(":d", &dynamic_router.interface);
///
///    // You can also add the logger service to log the request and response information,
///    // Recommended to add it to the top router so that it can log all the requests, 
///    // but you can also add it to a sub router if you only want to log the requests to that sub router.
///    var logger: seiz.service.logger.Logger = seiz.service.logger.Logger.init(&top_router.interface);
///
///    // Finally, initialize the server with the top router as the service, and start serving requests.
///    var server = seiz.server.Server.init(allocator, io, &logger.interface);
///    try server.serve("127.0.0.1", 4221);
/// ```
/// Again, the router is probably poorly designed. You could implement your own or implement a 
/// router builder of some sort. This Server struct accept any service that implement the HttpService
/// thank to the Service interface
pub const Server = struct {
    /// The I/O interface used to handle concurrent connections, 
    /// could be std.Io.Threaded or std.Io.Evented(once it support networking)
    io: std.Io,
    /// The actual service that the server serve, 
    /// it should be a struct that implement HttpService(anyerror).
    ///
    /// Typically it will be a logger wrap a router
    service: *HttpService(anyerror),
    /// The allocator used to allocate memory for the request, response, etc.
    /// the server will free all of its allocated memory after the response is sent, 
    /// so you don't need to worry about memory leak,
    allocator: Allocator,

    /// Starts the server and listen on the given host and port.
    ///
    ///
    /// If inner service return an error or parsing the request, the server will attempt to send 
    /// an internal server or bad request error response to the client respectively, 
    /// if it fails when creating the internal server error response or when send it to client, 
    /// it will log the error and then panic, since it is unrecoverable. But if it
    /// failed during parsing, it will simply send "HTTP/1.1 200 ok\r\n\r\n" to cleint
    pub fn serve(self: *Server, host: []const u8, port: u16) !void {
        const address = try std.Io.net.IpAddress.parseIp4(
            host, port
        );


        var listening = try address.listen(self.io, .{
            .mode = Socket.Mode.stream, 
            .protocol = Protocol.tcp,
            .reuse_address = true,
        });
        defer listening.deinit(self.io);


        var group: std.Io.Group = .init;
        defer group.cancel(self.io);

        // var x: usize = 0;
        while (true) {
            const connection = try listening.accept(self.io);
            // x += 1;

            group.async(self.io, handle, .{
                connection,
                self.io,
                self.allocator,
                self.service,
            });

            // if (x == 5 and x == 4) {
            //     break;
            // }
        }

        try group.await(self.io);
    }

    /// Initializes the server with the given allocator, I/O interface and service.
    pub fn init(allocator: Allocator, io: std.Io, s: *HttpService(anyerror)) Server {
        return .{
            .io = io,
            .service = s,
            .allocator = allocator,
        };
    }
};


fn handle(
    connection: std.Io.net.Stream,
    io: std.Io, 
    allocator: Allocator, 
    router: *HttpService(anyerror)
) void {
    defer connection.close(io);

    var keep_alive = true;


    var group: std.Io.Group = .init;
    defer group.cancel(io);
    while (keep_alive) {
        // Parse request
        var req = HttpRequest.init(io, connection, allocator) catch |e| {
            switch (e) {
                error.EndOfStream => break,
                else => {}
            }
            // Invalid request error
            var internal_rsp = HttpResponse.notFound(allocator) catch |unrecoverable_err| {
                std.log.err("Caught unrecoverable error: {any}\n", .{ unrecoverable_err });
                std.debug.dumpCurrentStackTrace(.{});
                @panic("Got unrecoverable error");
            }; 

            std.log.err("Caught request parsing error: {any}\n", .{ e });
            std.debug.dumpCurrentStackTrace(.{});
            var internal_rsp_string = internal_rsp.toString(allocator) catch |unrecoverable_err| {
                std.log.err("Caught error: {any}\n", .{ unrecoverable_err });
                std.debug.dumpCurrentStackTrace(.{});
                @panic("Got unrecoverable error");
            };
            defer internal_rsp_string.deinit(allocator);


            return;
        }; 

        if (req.header.get("Connection")) |con| {
            if (std.mem.eql(u8, con, "close")) {
                keep_alive = false;
            }
        }

        if (req.version == .@"HTTP/1.0") {
            keep_alive = false;
        }

        
        group.async(io, persistHandle, .{
            &req,
            io,
            connection,
            allocator,
            router
        });
    }
    group.await(io) catch |e| {
        std.log.err("Caught error: {any}\n", .{ e });
        std.debug.dumpCurrentStackTrace(.{});
    };
}

fn persistHandle(
    req: *HttpRequest,
    io: std.Io,
    connection: std.Io.net.Stream,
    allocator: Allocator,
    router: *HttpService(anyerror)
) void {
    defer req.deinit();
    // Handle Request
    var resp = router.call(req, io, allocator) catch |e| rsp_err_handle: {
        const internal_rsp = HttpResponse.internalServerError(allocator) catch | unrecoverable_err | {
            std.log.err("Caught unrecoverable error: {any}\n", .{ unrecoverable_err });
            std.debug.dumpCurrentStackTrace(.{});
            @panic("Got unrecoverable error");
        }; 


        std.log.err("Caught error: {any}\n", .{ e });
        std.debug.dumpCurrentStackTrace(.{});
        break :rsp_err_handle internal_rsp;
    }; 
    defer resp.deinit();

    if (req.header.get("Connection")) |con| {
        if (std.mem.eql(u8, con, "close")) {
            const key = allocator.dupe(u8, "Connection") catch |unrecoverable_err| {
                std.log.err("Caught unrecoverable error: {any}\n", .{ unrecoverable_err });
                std.debug.dumpCurrentStackTrace(.{});
                @panic("Got unrecoverable error");
            };

            const value = allocator.dupe(u8, "close") catch |unrecoverable_err| {
                std.log.err("Caught unrecoverable error: {any}\n", .{ unrecoverable_err });
                std.debug.dumpCurrentStackTrace(.{});
                @panic("Got unrecoverable error");
            };

            resp.headers.put(key, value) catch |unrecoverable_err| {
                std.log.err("Caught unrecoverable error: {any}\n", .{ unrecoverable_err });
                std.debug.dumpCurrentStackTrace(.{});
                @panic("Got unrecoverable error");
            };

        }
    }

    // Parse response
    var rsp_string = resp.toString(allocator) catch |e| parse_err_handle: { 
        std.log.err("Caught error: {any}\n", .{ e });
        std.debug.dumpCurrentStackTrace(.{});
        break :parse_err_handle std.ArrayList(u8).empty; 
    }; 
    defer rsp_string.deinit(allocator);

    const s = if (rsp_string.items.len == 0) "HTTP/1.1 200 ok\r\n\r\n" else rsp_string.items;
    response.sendResponse(io, connection, s) catch return;
}
