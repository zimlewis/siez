const std = @import("std");
const seiz = @import("siez");
const request = seiz.request;
const response = seiz.response;
const err = seiz.err;
const service = @import("binary/services/services.zig");

const Method = seiz.server.Method;
const HttpRequest = request.Request;
const Server = seiz.server.Server;
const Router = seiz.service.routers.Router;
const Service = seiz.service.Service;
const HttpResponse = response.Response;
const StaticRouter = seiz.service.routers.StaticRouter;

const UserAgentService = service.UserAgentService;
const CompressionService = service.CompressionService;
const EchoingService = service.EchoingService;


pub fn main(init: std.process.Init) !void {
    var dbg_alloc = std.heap.DebugAllocator(.{}).init;
    defer { 
        const check = dbg_alloc.deinit(); 
        if (check == .leak) {
            std.debug.print("Leaking", .{});
        }
        else {
            std.debug.print("Not leak", .{});
        }
    }
    const allocator = dbg_alloc.allocator();



    const io = init.io;
    // or
    // var threaded: std.Io.Threaded = .init(allocator, .{});
    // defer threaded.deinit();
    // const io = threaded.io();

    var user_agent: UserAgentService = UserAgentService.init();
    const user_agent_service = &user_agent.interface;

    var wait: seiz.service.WaitingService = seiz.service.WaitingService.init(5);
    const wait_service = &wait.interface;

    var top_service = UserAgentService.init();

    var top_router = Router.init(allocator); defer top_router.deinit();
    var user_agent_router = Router.init(allocator); defer user_agent_router.deinit();
    var b_router = Router.init(allocator); defer b_router.deinit();

    try top_router.addMethod(Method.GET, &top_service.interface); // serve '/' GET
    try top_router.addChildRoute("user-agent", &user_agent_router.interface); // add '/a' to the top router
    try top_router.addChildRoute("b", &b_router.interface); // add '/b' to the top router

    try user_agent_router.methods.put(Method.GET, user_agent_service); // serve '/a' GET
    try b_router.methods.put(Method.GET, wait_service); // serve '/b' GET

    // should avoid, this will add the example service which does not have
    // inner router and will handle every request to '/a/k' and its sub routes,
    // regardless of the method.
    // var another = seiz.service.ExampleService.init(3);
    // try a_router.addChildRoute("k", &another.interface);
    // correct way:
    var a_k_router = Router.init(allocator); defer a_k_router.deinit();
    try a_k_router.methods.put(Method.GET, user_agent_service); // serve '/a/k' GET
    try user_agent_router.addChildRoute("k", &a_k_router.interface);

    // Using dynamic route, this will match any route like '/a/*', 
    // and the matched part will be stored in the request's params map, 
    // and you can use it in the service to handle the request.
    var dynamic_router = Router.init(allocator); defer dynamic_router.deinit();
    try dynamic_router.methods.put(Method.GET, user_agent_service); // serve '/a/*' GET
    try user_agent_router.addChildRoute(":d", &dynamic_router.interface);

    var echo_router = Router.init(allocator); defer echo_router.deinit();
    try top_router.addChildRoute("echo", &echo_router.interface);

    var echo_inner_router = Router.init(allocator); defer echo_inner_router.deinit();
    try echo_router.addChildRoute(":str", &echo_inner_router.interface);

    var echo_service = EchoingService.init();
    try echo_inner_router.addMethod(Method.GET, &echo_service.interface);

    var file_router = try StaticRouter.init(allocator, "/tmp", io); defer file_router.deinit();

    try top_router.addChildRoute("files", &file_router.interface);


    // You can also add the logger service to log the request and response information,
    // Recommended to add it to the top router so that it can log all the requests, 
    // but you can also add it to a sub router if you only want to log the requests to that sub router.
    
    var compression = CompressionService.init(&top_router.interface);
    var logger: seiz.service.Logger = seiz.service.Logger.init(&compression.interface);
    // Finally, initialize the server with the top router as the service, and start serving requests.
    var server = seiz.server.Server.init(allocator, io, &logger.interface);
    try server.serve("0.0.0.0", 4221);

}

fn t() void {
}
