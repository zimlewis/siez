const seiz = @import("lib");
const service = seiz.service;
const std = @import("std");


const HttpService = seiz.server.HttpService(anyerror);
const HttpRequest = seiz.request.Request;
const HttpResponse = seiz.response.Response;
const HttpMethod = seiz.server.Method;
const StringHashMap = std.hash_map.StringHashMap;
const Allocator = std.mem.Allocator;
const HttpError = seiz.err.Error;
const Io = std.Io;



/// This router is not the best way to implement router. You can implement your own router.
/// The server just need the router to be a Service(HttpRequest, HttpResponse, anyerror) to work
pub const Router = struct {
    /// The inner router that this router contains, 
    /// it will be used to handle the request when 
    /// the request is not at the end of the route list, 
    /// and it will pass the request to the next router 
    /// in the inner router until it reaches the end of 
    /// the route list, then it will use the method 
    /// table to find the service to handle the request
    ///
    /// The service on this table might not be actual router,
    /// it can be any service so if you need to wrap a whole 
    /// route in a middleware you can pass the middleware service 
    /// here. But the middleware should call the router as its inner
    /// service to make sure the request land on the right method
    ///
    /// You must not change this field by hand, it will cause double free or memory leak
    inner_router: StringHashMap(*HttpService),
    /// This is the method table, it will be used to handle request 
    /// if the request is at the correct subrout base on the 
    /// request's method
    ///
    /// The service on this table should be the actual 
    /// handler that can handle the request, or a middleware that wrap
    /// arround a handler.
    ///
    /// You must not change this field by hand, it will cause double free or memory leak
    methods: std.AutoHashMap(HttpMethod, *HttpService),
    /// This is the wildcard route, it will be used to handle 
    /// request when the request path match the wildcard route.
    /// each router can only have one wildcard route and it will
    /// be used when the next request target doesn't match any of
    /// inner_router key.
    ///
    /// You should use the addChildRoute wildcard route, if you edit
    /// this by hand the server could crash
    wildcard: ?[]const u8,
    /// The allocator that this router use, it will 
    /// be used to allocate memory for the response 
    /// when the request is not found or method not allowed
    /// as well as the method map and the inner router map.
    ///
    /// You must not change this field by hand as it will be used to
    /// free its memory, misplace this field could panic the server
    /// and/or cause memory leak
    allocator: Allocator,
    /// The interface that use to call the handler
    /// 
    /// Don't change this field by hand as it will 
    /// cause the call function not work and panic the server
    interface: HttpService,



    const vtable = HttpService.VTable {
        .callFn = callImpl
    };

    /// Add a method to the current subroute, this will activate the method
    /// if the request is at the correct subroute, then it will attempt to look
    /// for the service in the method table based on the request's method.
    /// If the method is not in the method table, then it will return method not allowed error
    ///
    /// For example:
    /// ```zig
    ///     const root_router = Router.init(allocator); // This is the root route and will handle '/' path
    ///     defer root_router.deinit();
    ///     try root_router.addMethod(.GET, &get_handler); // This will make the root router handle GET request with get_handler
    ///     try root_router.addMethod(.POST, &post_handler); // This will make the root router handle POST request with post_handler
    /// ```
    ///
    /// Note: the example above doesn't have any child route yet, 
    /// it will only handle request with '/' path, 
    /// if you want to add child route, please check addChildRoute function
    pub fn addMethod(self: *Router, method: HttpMethod, s: *HttpService) !void {
        try self.methods.put(method, s);
    }

    /// Add a child route to the current router, this will make the current 
    /// router pass the request to the child router if the request path match the child route,
    /// if the request havent as its correct subroute depth yet, but it cannot find the child route
    /// in the inner router, then it will return not found error.
    ///
    /// You can also use the ':' prefix to add a wildcard route.
    ///
    /// For example:
    /// ```zig
    ///    const root_router = Router.init(allocator); // This is the root route and will handle '/' path
    ///    const a_router = Router.init(allocator); defer a_router.deinit();// This router doesn't do anything yet
    ///    const b_router = Router.init(allocator); defer b_router.deinit(); // Same as a_router
    ///
    ///    try root_router.addChildRoute("a", &a_router.interface); // This will make the root router pass the request to a_router when the request path is '/a'
    ///    try root_router.addChildRoute("b", &b_router.interface); // This will make the root router pass the request to b_router when the request path is '/b'
    ///    
    ///    const a_b_router = Router.init(allocator); defer a_b_router.deinit();     
    ///    try a_router.addChildRoute("b", &a_b_router.interface); // This will make the a_router pass the request to the a_b_router router if it receive a request with path '/a/b'
    ///    
    ///    const b_a_router = Router.init(allocator); defer b_a_router.deinit();
    ///    try b_router.addChildRoute("a", &b_a_router.interface); // This will make the b_router pass the request to the b_a_router router if it receive a request with path '/b/a'
    ///
    ///    const dynamic_router = Router.init(allocator); defer dynamic_router.deinit();
    ///    try root_router.addChildRoute(":d", &dynamic_router.interface); // This will make the root router pass the request to dynamic_router when the request path match '/{anything}', and the matched part will be stored in the request's params map with key 'd'
    ///
    /// ```
    /// 
    /// Note: the example above doesn't have any method handle yet, it will always return method not allowed
    /// or not found error. Please check addMethod function 
    pub fn addChildRoute(self: *Router, route: []const u8, s: *HttpService) !void {
        if (std.mem.startsWith(u8, route, ":")) {
            if (route.len < 2) {
                @panic("Wildcard route must have a name");
            }
            self.wildcard = route;
        }
        try self.inner_router.put(route, s);
    }

    fn callImpl(ptr: *HttpService, req: *HttpRequest, io: std.Io, allocator: Allocator) anyerror!HttpResponse {
        const self: *Router = @fieldParentPtr("interface", ptr);
        var handle_service: *HttpService = undefined;
        const method = req.method;


        // Mean this is the subroute has the method the request needed
        if (req.current_route == req.routes_order.items.len) {
            // If this is the route request needed but the method table cannot find the method of the 
            // request, then the request is not good
            handle_service = self.methods.get(method) orelse { 
                // If there is atleast one key in methods table, this is a method not allowed error.
                // If not then this is not found
                // TODO: return proper error


                if (self.methods.count() >= 1) {
                    return HttpError.MethodNotAllowed;
                }

                return HttpResponse.notFound(allocator);
            };
        }
        // Mean this is not the route we're searching for, pass it in the next router and let the service
        // inside that handle the rest
        else if (req.current_route < req.routes_order.items.len) {
            const next_target = req.routes_order.items[req.current_route];
            handle_service = if (self.inner_router.get(next_target)) |router| find_router: {
                if (self.wildcard) |wildcard| {
                    if (std.mem.eql(u8, next_target, wildcard)) {
                        try req.params.put(
                            try allocator.dupe(u8, wildcard[1..]), 
                            try allocator.dupe(u8, next_target)
                        );
                    }
                }
                break :find_router router;
            }
            else check_wildcard: {
                if (self.wildcard) |wildcard| {
                    // TODO: attach wildcard value to request
                    try req.params.put(
                        try allocator.dupe(u8, wildcard[1..]), 
                        try allocator.dupe(u8, next_target)
                    );
                    break :check_wildcard self.inner_router.get(wildcard).?;
                }
                return HttpResponse.notFound(allocator);
            };
        }
        else {
            // technically unreachable because it will return after the first case can't find 
            // the method so the current_route can't never be larger than items length but still need 
            // return a 404 just in case
            // TODO: return a proper error
            return HttpResponse.notFound(allocator);
        }

        req.current_route += 1;
        const rsp = handle_service.call(req, io, allocator);


        _ = .{ io };

        return rsp;
    }

    pub fn deinit(self: *Router) void {
        self.inner_router.deinit();
        self.methods.deinit();
    }

    /// Initializes the Router with the given allocator, 
    /// it will create an empty method table and inner router map.
    ///
    /// remember to call deinit function to free the memory of 
    /// the method table and inner router map when you don't 
    /// need the router anymore, otherwise it will cause memory leak.
    /// Usually you typically call deinit() after the server is shutdown,
    /// so the reccommend way is to call defer route.deinit() in the 
    /// same scope the server live
    pub fn init(allocator: Allocator) Router {
        const inner_router = StringHashMap(*HttpService).init(allocator);
        const methods = std.AutoHashMap(HttpMethod, *HttpService).init(allocator);

        return .{
            .methods = methods,
            .inner_router = inner_router,
            .allocator = allocator,
            .interface = .{
                .vtable = &vtable
            },
            .wildcard = null,
        };
    }
};


pub const StaticRouter = struct {
    get_service: *service.static.GetStaticService,
    post_service: *service.static.PostStaticService,
    /// The allocator that this router use, it will 
    /// be used to allocate memory for the response 
    /// when the request is not found or method not allowed
    /// as well as the method map and the inner router map.
    ///
    /// You must not change this field by hand as it will be used to
    /// free its memory, misplace this field could panic the server
    /// and/or cause memory leak
    allocator: Allocator,
    /// The interface that use to call the handler
    /// 
    /// Don't change this field by hand as it will 
    /// cause the call function not work and panic the server
    interface: HttpService,



    const vtable = HttpService.VTable {
        .callFn = callImpl
    };


    fn callImpl(ptr: *HttpService, req: *HttpRequest, io: std.Io, allocator: Allocator) anyerror!HttpResponse {
        const self: *StaticRouter = @fieldParentPtr("interface", ptr);
        
        var file_subpath: std.ArrayList(u8) = .empty; defer file_subpath.deinit(allocator);
        var i: usize = 0;
        for (req.routes_order.items[req.current_route..]) |r| {
            try file_subpath.appendSlice(allocator, r);
            if (i < req.routes_order.items[req.current_route..].len - 1){
                try file_subpath.append(allocator, '/');
            }
            i += 1;
        }


        // A request get passed to this mean the rest of the request subroute is dir in the file system
        try req.params.put(
            try allocator.dupe(u8, "file_subpath"), 
            try allocator.dupe(u8, file_subpath.items)
        );

        const rsp = switch (req.method) {
            .GET => self.get_service.interface.call(req, io, allocator),
            .POST => self.post_service.interface.call(req, io, allocator),
            else => HttpResponse.methodNotAllowed(allocator),
        };

        return rsp;
    }

    pub fn deinit(self: *StaticRouter) void {
        self.get_service.deinit();
        self.post_service.deinit();
        self.allocator.destroy(self.get_service);
    }

    pub fn init(allocator: Allocator, dir: []const u8, io: std.Io) !StaticRouter {
        const get_service = try allocator.create(service.static.GetStaticService);
        get_service.* =  try service.static.GetStaticService.init(dir, io);
        const post_service = try allocator.create(service.static.PostStaticService);
        post_service.* = try service.static.PostStaticService.init(dir, io);


        return .{
            .post_service = post_service,
            .get_service = get_service,
            .allocator = allocator,
            .interface = .{
                .vtable = &vtable
            },
        };
    }
};


// Old router just for reference
// pub const Router = struct {
//     const vtable = HttpService.VTable {
//         .callFn = callImpl
//     };
//
//     get_routes: StringHashMap(*HttpService),
//     head_routes: StringHashMap(*HttpService),
//     post_routes: StringHashMap(*HttpService),
//     put_routes: StringHashMap(*HttpService),
//     delete_routes: StringHashMap(*HttpService),
//     patch_routes: StringHashMap(*HttpService),
//     options_routes: StringHashMap(*HttpService),
//     trace_routes: StringHashMap(*HttpService),
//     connect_routes: StringHashMap(*HttpService),
//
//     interface: HttpService,
//     io: Io,
//     allocator: Allocator,
//
//     fn callImpl(ptr: *HttpService, req: *HttpRequest, io: std.Io) HttpError!HttpResponse {
//         const self: *Router = @fieldParentPtr("interface", ptr);
//
//
//         const target = req.target;
//         const method = req.method;
//
//         const routes = self.getRoutesOfMethod(method);
//         const route = routes.get(target) orelse return HttpResponse {
//             .t_v = 0
//         };
//
//
//
//         var fut = io.async(HttpService.call, .{
//             route, req, io
//         });
//
//         const resp = fut.await(io);
//
//
//
//         return resp;
//     }
//
//     pub fn deinit(self: *Router) void {
//         self.get_routes.deinit();
//         self.head_routes.deinit();
//         self.post_routes.deinit();
//         self.put_routes.deinit();
//         self.delete_routes.deinit();
//         self.patch_routes.deinit();
//         self.options_routes.deinit();
//         self.trace_routes.deinit();
//         self.connect_routes.deinit();
//     }
//
//     pub fn init(allocator: Allocator, io: Io) Router {
//         const get_routes: StringHashMap(*HttpService) = .init(allocator);
//         const head_routes: StringHashMap(*HttpService) = .init(allocator);
//         const post_routes: StringHashMap(*HttpService) = .init(allocator);
//         const put_routes: StringHashMap(*HttpService) = .init(allocator);
//         const delete_routes: StringHashMap(*HttpService) = .init(allocator);
//         const patch_routes: StringHashMap(*HttpService) = .init(allocator);
//         const options_routes: StringHashMap(*HttpService) = .init(allocator);
//         const trace_routes: StringHashMap(*HttpService) = .init(allocator);
//         const connect_routes: StringHashMap(*HttpService) = .init(allocator);
//
//         return .{
//             .get_routes = get_routes,
//             .head_routes = head_routes,
//             .post_routes = post_routes,
//             .put_routes = put_routes,
//             .delete_routes = delete_routes,
//             .patch_routes = patch_routes,
//             .options_routes = options_routes,
//             .trace_routes = trace_routes,
//             .connect_routes = connect_routes,
//
//             .io = io,
//             .allocator = allocator,
//
//             .interface = .{
//                 .vtable = &vtable,
//             },
//
//         };
//     }
//
//     pub fn getRoutesOfMethod(self: *Router, method: seiz.server.Method) *std.hash_map.StringHashMap(*HttpService) {
//         const routes_container: *std.hash_map.StringHashMap(*HttpService) = switch (method) {
//             .GET => &self.get_routes,
//             .HEAD => &self.head_routes,
//             .POST => &self.post_routes,
//             .PUT => &self.put_routes,
//             .DELETE => &self.delete_routes,
//             .PATCH => &self.patch_routes,
//             .OPTIONS => &self.options_routes,
//             .TRACE => &self.trace_routes,
//             .CONNECT => &self.connect_routes,
//         };
//
//         return routes_container;
//     }
//
// };
