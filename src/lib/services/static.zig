const std = @import("std");
const seiz = @import("lib");
const service = seiz.service;

const Allocator = std.mem.Allocator;
const HttpRequest = seiz.request.Request;
const HttpResponse = seiz.response.Response;
const ServiceInterface = seiz.service.Service(HttpRequest, HttpResponse, anyerror);

pub const StaticServiceError = error {
    DirectoryDoesNotExist,
};


pub const PostStaticService = struct {
    const implementation = ServiceInterface {
        .vtable = &ServiceInterface.VTable {
            .callFn = callImpl
        }
    };

    root: []const u8,
    interface: ServiceInterface,
    io: std.Io,
    dir: std.Io.Dir,

    // :file_subpath
    fn callImpl(ptr: *ServiceInterface, req: *HttpRequest, io: std.Io, allocator: Allocator) anyerror!HttpResponse {
        const self: *PostStaticService = @fieldParentPtr("interface", ptr);

        const file_subpath = req.params.get("file_subpath") orelse {
            return HttpResponse.notFound(allocator);
        };

        var file_buffer: [1024]u8 = undefined;
        @memset(&file_buffer, 0);
        var file = try self.dir.createFile(io, file_subpath, .{
            .exclusive = true
        }); defer file.close(io);
        var writer = file.writer(io, &file_buffer);

        _ = try writer.interface.write(req.body);
        try writer.flush();


        return HttpResponse.created(allocator);
    }

    pub fn deinit(self: *PostStaticService) void {
        self.dir.close(self.io);
    }

    pub fn init(root: []const u8, io: std.Io) StaticServiceError!PostStaticService {
        const dir = std.Io.Dir.openDirAbsolute(io, root, .{}) catch return StaticServiceError.DirectoryDoesNotExist;
        return .{
            .dir = dir,
            .io = io,
            .root = root,
            .interface = implementation 
        };
    }
};

pub const GetStaticService = struct {
    const implementation = ServiceInterface {
        .vtable = &ServiceInterface.VTable {
            .callFn = callImpl
        }
    };

    root: []const u8,
    interface: ServiceInterface,
    io: std.Io,
    dir: std.Io.Dir,

    // :file_subpath
    fn callImpl(ptr: *ServiceInterface, req: *HttpRequest, io: std.Io, allocator: Allocator) anyerror!HttpResponse {
        const self: *GetStaticService = @fieldParentPtr("interface", ptr);

        const file_subpath = req.params.get("file_subpath") orelse {
            return HttpResponse.notFound(allocator);
        };

        _ = .{io};

        

        const file = self.dir.openFile(self.io, file_subpath, .{}) catch {
            return HttpResponse.notFound(allocator);
        };


        return HttpResponse.file(allocator, file, io);
    }

    pub fn deinit(self: *GetStaticService) void {
        self.dir.close(self.io);
    }

    pub fn init(root: []const u8, io: std.Io) StaticServiceError!GetStaticService {
        const dir = std.Io.Dir.openDirAbsolute(io, root, .{}) catch return StaticServiceError.DirectoryDoesNotExist;
        return .{
            .dir = dir,
            .io = io,
            .root = root,
            .interface = implementation 
        };
    }
};
