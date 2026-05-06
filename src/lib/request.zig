const std = @import("std");
const seiz = @import("lib");

const Stream = std.Io.net.Stream;
const Allocator = std.mem.Allocator;
const ArrayList = std.ArrayList;

const Method = seiz.server.Method;
const Version = seiz.server.Version;
const HttpHeader = seiz.server.HttpHeader;


/// A struct to represent an HTTP request, 
/// including the method, target, version, 
/// headers, and body.
pub const Request = struct {
    /// The HTTP method of the request, such as GET, POST, etc.
    method: Method,
    /// The target of the request, which is the path part of the URL.
    target: []const u8,
    /// The HTTP version of the request, such as HTTP/1.0 or HTTP/1.1.
    version: Version,
    /// The allocator used to allocate memory for the request, such as the target, headers, and body.
    allocator: std.mem.Allocator,
    /// The headers of the request, stored in a hash map.
    header: HttpHeader,
    /// The body of the request as a byte array.
    body: []const u8,
    params: std.StringHashMap([]const u8),

    /// You should not worry about this field, it is with the router of this library.
    /// And likely will be replaced in the future
    routes_order: std.ArrayList([]const u8),
    /// You should not worry about this field, it is with the router of this library
    /// And likely will be replaced in the future
    current_route: usize,


    pub fn deinit(self: *Request) void {
        self.allocator.free(self.target);
        var iter = self.header.iterator();
        while (iter.next()) |entry| {
            self.allocator.free(entry.key_ptr.*);
            self.allocator.free(entry.value_ptr.*);
        }
        var params_iter = self.params.iterator();
        while (params_iter.next()) |entry| {
            self.allocator.free(entry.key_ptr.*);
            self.allocator.free(entry.value_ptr.*);
        }
        self.params.deinit();
        self.header.deinit();
        self.allocator.free(self.body);
        self.routes_order.deinit(self.allocator);
    }

    /// Initializes a Request struct by reading from the given connection stream.
    /// You generally doesn't call this request by hand, it will be the job of the server
    /// unless you implement the server of your own
    pub fn init(io: std.Io, connection: Stream, allocator: std.mem.Allocator) !Request {
        var connection_buffer: [1024]u8 = undefined;
        @memset(&connection_buffer, 0);
        var reader = connection.reader(io, &connection_buffer);

        var header_buffer: [1024]u8 = undefined;
        @memset(&header_buffer, 0);

        // Read the request line;
        try readToBody(&reader.interface, &header_buffer);

        // TODO: handle this error
        const first_crlf = std.mem.indexOf(u8, &header_buffer, "\r\n").?; // A http request have at least 2 CRLF
                                                                          
        const raw_request_line = header_buffer[0..first_crlf];
        const raw_header = header_buffer[first_crlf + 2..];
        
        const header = try parseHeader(raw_header, allocator);
        const request_line = parseRequestLine(raw_request_line);
        const owned_target = try allocator.dupe(u8, request_line.@"1");

        const length_string = header.get("Content-Length") orelse "0";
        const length = std.fmt.parseInt(usize, length_string, 10) catch 0;

        const body_temp = try (&reader.interface).take(length);
        const body = try allocator.dupe(u8, body_temp);

        var routes_order: ArrayList([]const u8) = .empty;
        var target_iter = std.mem.splitSequence(u8, owned_target[1..], "/");

        while (target_iter.next()) |route| {
            try routes_order.append(allocator, route);
        }

        // TODO: improve logic to remove empty level
        if (routes_order.items.len > 0 and routes_order.items[0].len == 0) {
            // Remove the first top level if it's empty
            _ = routes_order.orderedRemove(0);
        }
        if (routes_order.items.len > 0 and routes_order.items[routes_order.items.len - 1].len == 0) {
            _ = routes_order.pop();
        } 
        
        const params = std.StringHashMap([]const u8).init(allocator);

        const request = Request {
            .params = params,
            .header = header,
            .method = request_line.@"0",
            .target = owned_target,
            .version = request_line.@"2",
            .allocator = allocator,
            .body = body,
            .routes_order = routes_order,
            .current_route = 0,
        };


        return request;
    }
};


fn readToBody(reader: *std.Io.Reader, buffer: []u8) !void {
    var start_index: u64 = 0;
    while (true) {
        const next_line = try reader.takeDelimiterInclusive('\n');
        const len = next_line.len;

        @memcpy(
            buffer[start_index..(start_index + len)], 
            next_line[0..]
        );

        if (std.mem.eql(u8, next_line, "\r\n")) { break; }


        start_index += len;
    }
}


fn parseHeader(raw_header: []const u8, allocator: Allocator) !HttpHeader {
    var iter = std.mem.splitSequence(u8, raw_header, "\r\n");
    var header_map = HttpHeader.init(allocator);
    while (iter.next()) |header| {
        const pos = std.mem.find(u8, header, ": ") orelse { continue; };

        const header_name: []const u8 = try allocator.dupe(u8, header[0..pos]);
        const header_value: []const u8 = try allocator.dupe(u8, header[(pos + 2)..]);


        try header_map.put(header_name, header_value);
    }

    return header_map;
}

fn parseRequestLine(raw_request_line: []const u8) struct { Method, []const u8, Version } {
    var iter = std.mem.splitSequence(u8, raw_request_line, " ");

    // TODO: handle this error
    const method_string = iter.next().?;
    const target = iter.next().?;
    const version_string = iter.next().?;

    const method = Method.fromString(method_string).?;
    const version = Version.fromString(version_string).?;

    return .{
        method, target, version
    };
}
