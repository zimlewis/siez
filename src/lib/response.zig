const std = @import("std");
const seiz = @import("lib");

const Stream = std.Io.net.Stream;
const HttpVersion = seiz.server.Version;
const StringHashMap = std.hash_map.StringHashMap;
const ArrayList = std.ArrayList;
const Allocator = std.mem.Allocator;
const File = std.Io.File;
const Header =seiz.server.HttpHeader;

/// All standard HTTP response status codes as a tagged union.
/// Groups are: 1xx Informational, 2xx Success, 3xx Redirection,
/// 4xx Client Error, 5xx Server Error.
pub const HttpStatus = enum {
    // -------------------------------------------------------------------------
    // 1xx Informational
    // -------------------------------------------------------------------------
    @"100", // Continue
    @"101", // Switching Protocols
    @"102", // Processing (WebDAV)
    @"103", // Early Hints
 
    // -------------------------------------------------------------------------
    // 2xx Success
    // -------------------------------------------------------------------------
    @"200", // OK
    @"201", // Created
    @"202", // Accepted
    @"203", // Non-Authoritative Information
    @"204", // No Content
    @"205", // Reset Content
    @"206", // Partial Content
    @"207", // Multi-Status (WebDAV)
    @"208", // Already Reported (WebDAV)
    @"226", // IM Used
 
    // -------------------------------------------------------------------------
    // 3xx Redirection
    // -------------------------------------------------------------------------
    @"300", // Multiple Choices
    @"301", // Moved Permanently
    @"302", // Found
    @"303", // See Other
    @"304", // Not Modified
    @"305", // Use Proxy
    @"307", // Temporary Redirect
    @"308", // Permanent Redirect
 
    // -------------------------------------------------------------------------
    // 4xx Client Error
    // -------------------------------------------------------------------------
    @"400", // Bad Request
    @"401", // Unauthorized
    @"402", // Payment Required
    @"403", // Forbidden
    @"404", // Not Found
    @"405", // Method Not Allowed
    @"406", // Not Acceptable
    @"407", // Proxy Authentication Required
    @"408", // Request Timeout
    @"409", // Conflict
    @"410", // Gone
    @"411", // Length Required
    @"412", // Precondition Failed
    @"413", // Content Too Large
    @"414", // URI Too Long
    @"415", // Unsupported Media Type
    @"416", // Range Not Satisfiable
    @"417", // Expectation Failed
    @"418", // I'm a Teapot (RFC 2324)
    @"421", // Misdirected Request
    @"422", // Unprocessable Content (WebDAV)
    @"423", // Locked (WebDAV)
    @"424", // Failed Dependency (WebDAV)
    @"425", // Too Early
    @"426", // Upgrade Required
    @"428", // Precondition Required
    @"429", // Too Many Requests
    @"431", // Request Header Fields Too Large
    @"451", // Unavailable For Legal Reasons
 
    // -------------------------------------------------------------------------
    // 5xx Server Error
    // -------------------------------------------------------------------------
    @"500", // Internal Server Error
    @"501", // Not Implemented
    @"502", // Bad Gateway
    @"503", // Service Unavailable
    @"504", // Gateway Timeout
    @"505", // HTTP Version Not Supported
    @"506", // Variant Also Negotiates
    @"507", // Insufficient Storage (WebDAV)
    @"508", // Loop Detected (WebDAV)
    @"510", // Not Extended
    @"511", // Network Authentication Required
 
    /// Returns the numeric status code as a u16.
    pub fn code(self: HttpStatus) u16 {
        return switch (self) {
            .@"100" => 100,
            .@"101" => 101,
            .@"102" => 102,
            .@"103" => 103,
            .@"200" => 200,
            .@"201" => 201,
            .@"202" => 202,
            .@"203" => 203,
            .@"204" => 204,
            .@"205" => 205,
            .@"206" => 206,
            .@"207" => 207,
            .@"208" => 208,
            .@"226" => 226,
            .@"300" => 300,
            .@"301" => 301,
            .@"302" => 302,
            .@"303" => 303,
            .@"304" => 304,
            .@"305" => 305,
            .@"307" => 307,
            .@"308" => 308,
            .@"400" => 400,
            .@"401" => 401,
            .@"402" => 402,
            .@"403" => 403,
            .@"404" => 404,
            .@"405" => 405,
            .@"406" => 406,
            .@"407" => 407,
            .@"408" => 408,
            .@"409" => 409,
            .@"410" => 410,
            .@"411" => 411,
            .@"412" => 412,
            .@"413" => 413,
            .@"414" => 414,
            .@"415" => 415,
            .@"416" => 416,
            .@"417" => 417,
            .@"418" => 418,
            .@"421" => 421,
            .@"422" => 422,
            .@"423" => 423,
            .@"424" => 424,
            .@"425" => 425,
            .@"426" => 426,
            .@"428" => 428,
            .@"429" => 429,
            .@"431" => 431,
            .@"451" => 451,
            .@"500" => 500,
            .@"501" => 501,
            .@"502" => 502,
            .@"503" => 503,
            .@"504" => 504,
            .@"505" => 505,
            .@"506" => 506,
            .@"507" => 507,
            .@"508" => 508,
            .@"510" => 510,
            .@"511" => 511,
        };
    }
 
    /// Returns the canonical reason phrase for the status code.
    pub fn phrase(self: HttpStatus) []const u8 {
        return switch (self) {
            .@"100" => "Continue",
            .@"101" => "Switching Protocols",
            .@"102" => "Processing",
            .@"103" => "Early Hints",
            .@"200" => "OK",
            .@"201" => "Created",
            .@"202" => "Accepted",
            .@"203" => "Non-Authoritative Information",
            .@"204" => "No Content",
            .@"205" => "Reset Content",
            .@"206" => "Partial Content",
            .@"207" => "Multi-Status",
            .@"208" => "Already Reported",
            .@"226" => "IM Used",
            .@"300" => "Multiple Choices",
            .@"301" => "Moved Permanently",
            .@"302" => "Found",
            .@"303" => "See Other",
            .@"304" => "Not Modified",
            .@"305" => "Use Proxy",
            .@"307" => "Temporary Redirect",
            .@"308" => "Permanent Redirect",
            .@"400" => "Bad Request",
            .@"401" => "Unauthorized",
            .@"402" => "Payment Required",
            .@"403" => "Forbidden",
            .@"404" => "Not Found",
            .@"405" => "Method Not Allowed",
            .@"406" => "Not Acceptable",
            .@"407" => "Proxy Authentication Required",
            .@"408" => "Request Timeout",
            .@"409" => "Conflict",
            .@"410" => "Gone",
            .@"411" => "Length Required",
            .@"412" => "Precondition Failed",
            .@"413" => "Content Too Large",
            .@"414" => "URI Too Long",
            .@"415" => "Unsupported Media Type",
            .@"416" => "Range Not Satisfiable",
            .@"417" => "Expectation Failed",
            .@"418" => "I'm a Teapot",
            .@"421" => "Misdirected Request",
            .@"422" => "Unprocessable Content",
            .@"423" => "Locked",
            .@"424" => "Failed Dependency",
            .@"425" => "Too Early",
            .@"426" => "Upgrade Required",
            .@"428" => "Precondition Required",
            .@"429" => "Too Many Requests",
            .@"431" => "Request Header Fields Too Large",
            .@"451" => "Unavailable For Legal Reasons",
            .@"500" => "Internal Server Error",
            .@"501" => "Not Implemented",
            .@"502" => "Bad Gateway",
            .@"503" => "Service Unavailable",
            .@"504" => "Gateway Timeout",
            .@"505" => "HTTP Version Not Supported",
            .@"506" => "Variant Also Negotiates",
            .@"507" => "Insufficient Storage",
            .@"508" => "Loop Detected",
            .@"510" => "Not Extended",
            .@"511" => "Network Authentication Required",
        };
    }
 
    /// Parses a u16 into an HttpStatus, or returns null for unknown codes.
    pub fn fromCode(c: u16) ?HttpStatus {
        return switch (c) {
            100 => .@"100",
            101 => .@"101",
            102 => .@"102",
            103 => .@"103",
            200 => .@"200",
            201 => .@"201",
            202 => .@"202",
            203 => .@"203",
            204 => .@"204",
            205 => .@"205",
            206 => .@"206",
            207 => .@"207",
            208 => .@"208",
            226 => .@"226",
            300 => .@"300",
            301 => .@"301",
            302 => .@"302",
            303 => .@"303",
            304 => .@"304",
            305 => .@"305",
            307 => .@"307",
            308 => .@"308",
            400 => .@"400",
            401 => .@"401",
            402 => .@"402",
            403 => .@"403",
            404 => .@"404",
            405 => .@"405",
            406 => .@"406",
            407 => .@"407",
            408 => .@"408",
            409 => .@"409",
            410 => .@"410",
            411 => .@"411",
            412 => .@"412",
            413 => .@"413",
            414 => .@"414",
            415 => .@"415",
            416 => .@"416",
            417 => .@"417",
            418 => .@"418",
            421 => .@"421",
            422 => .@"422",
            423 => .@"423",
            424 => .@"424",
            425 => .@"425",
            426 => .@"426",
            428 => .@"428",
            429 => .@"429",
            431 => .@"431",
            451 => .@"451",
            500 => .@"500",
            501 => .@"501",
            502 => .@"502",
            503 => .@"503",
            504 => .@"504",
            505 => .@"505",
            506 => .@"506",
            507 => .@"507",
            508 => .@"508",
            510 => .@"510",
            511 => .@"511",
            else => null,
        };
    }
 
    /// Returns true for 1xx codes.
    pub fn isInformational(self: HttpStatus) bool {
        return self.code() / 100 == 1;
    }
 
    /// Returns true for 2xx codes.
    pub fn isSuccess(self: HttpStatus) bool {
        return self.code() / 100 == 2;
    }
 
    /// Returns true for 3xx codes.
    pub fn isRedirection(self: HttpStatus) bool {
        return self.code() / 100 == 3;
    }
 
    /// Returns true for 4xx codes.
    pub fn isClientError(self: HttpStatus) bool {
        return self.code() / 100 == 4;
    }
 
    /// Returns true for 5xx codes.
    pub fn isServerError(self: HttpStatus) bool {
        return self.code() / 100 == 5;
    }
};

/// Represents an HTTP response, including the status line, headers, and body.
/// Has a toString function that return a formatted http response
/// which is to pass sendResponse to send it to the client. 
/// You can use the helper functions like text, 
/// notFound, ok, etc. to create common responses.
///
/// Remember to call deinit after successfully sending 
/// the response to free the allocated memory if you implemented
/// your own server.
pub const Response = struct {
    version: HttpVersion,
    code: HttpStatus,
    headers: Header,
    body: []const u8,
    allocator: Allocator,

    pub fn deinit(self: *Response) void {
        self.allocator.free(self.body);
        var headers_iter = self.headers.iterator();
        while (headers_iter.next()) |e| {
            const key_ptr = e.key_ptr;
            const value_ptr = e.value_ptr;

            self.allocator.free(key_ptr.*);
            self.allocator.free(value_ptr.*);
        }
        self.headers.deinit();
    }

    pub fn file(allocator: Allocator, f: File, io: std.Io) !Response {
        defer f.close(io);
        const length = try f.length(io);
        if (length > 1024 * 1024) {
            return Response.text(allocator, "To large");
        }
        const buffer = try allocator.alloc(u8, length);
        @memset(buffer, 0);

        var file_buffer = try allocator.alloc(u8, length);

        var reader = f.reader(io, buffer);
        file_buffer = reader.interface.take(length) catch return Response.notFound(allocator);

        var headers = Header.init(allocator);
        try headers.put(
            try allocator.dupe(u8, "Content-Type"),
            try allocator.dupe(u8, "application/octet-stream")
        );
        const content_length = try std.fmt.allocPrint(allocator, "{d}", .{ length });
        try headers.put(
            try allocator.dupe(u8, "Content-Length"),
            content_length
        );

        return Response {
            .allocator = allocator,
            .version = HttpVersion.@"HTTP/1.1",
            .code = HttpStatus.@"200",
            .headers = headers,
            .body = file_buffer
        };
    }

    /// Creates a text/plain response with the given content.
    pub fn text(allocator: Allocator, content: []const u8) !Response {
        const content_length = try std.fmt.allocPrint(allocator, "{d}", .{ content.len });
        // _ = try std.fmt.bufPrint(&content_length, "{}", .{ content.len });


        var headers = Header.init(allocator);
        try headers.put(
            try allocator.dupe(u8, "Content-Type"),
            try allocator.dupe(u8, "text/plain")
        );
        try headers.put(
            try allocator.dupe(u8, "Content-Length"),
            content_length
        );

        const body = try allocator.dupe(u8, content);

        return .{
            .allocator = allocator,
            .version = HttpVersion.@"HTTP/1.1",
            .code = HttpStatus.@"200",
            .headers = headers,
            .body = body 
        };
    }

    /// Return request's User-Agent header as a text/plain response,
    /// this is just a challenge on codecrafter.com, you can ignore this function
    pub fn testResponse(allocator: Allocator) !Response {
        var headers = Header.init(allocator);
        try headers.put(
            try allocator.dupe(u8, "Content-Type"),
            try allocator.dupe(u8, "text/plain")
        );
        try headers.put(
            try allocator.dupe(u8, "Content-Length"), 
            try allocator.dupe(u8, "12")
        );

        const body = try allocator.dupe(u8, "foobar/1.2.3");

        return .{
            .allocator = allocator,
            .version = HttpVersion.@"HTTP/1.1",
            .code = HttpStatus.@"200",
            .headers = headers,
            .body = body 
        };
    }

    pub fn internalServerError(allocator: Allocator) !Response {
        const headers = Header.init(allocator);
        const body = try allocator.alloc(u8, 0); // empty body
        return .{
            .allocator = allocator,
            .version = HttpVersion.@"HTTP/1.1",
            .code = HttpStatus.@"500",
            .headers = headers,
            .body = body
        };
    }

    pub fn methodNotAllowed(allocator: Allocator) !Response {
        const headers = Header.init(allocator);
        const body = try allocator.alloc(u8, 0); // 
        return .{
            .allocator = allocator,
            .version = HttpVersion.@"HTTP/1.1",
            .code = HttpStatus.@"405",
            .headers = headers,
            .body = body
        };
    }

    /// Creates a 404 Not Found response with no body.
    pub fn notFound(allocator: Allocator) !Response {
        const headers = Header.init(allocator);
        const body = try allocator.alloc(u8, 0); // 
        return .{
            .allocator = allocator,
            .version = HttpVersion.@"HTTP/1.1",
            .code = HttpStatus.@"404",
            .headers = headers,
            .body = body
        };
    }

    /// Creates a 200 OK response with no body.
    pub fn ok(allocator: Allocator) !Response {
        const headers = Header.init(allocator);
        const body = try allocator.alloc(u8, 0);
        return .{
            .allocator = allocator,
            .version = HttpVersion.@"HTTP/1.1",
            .code = HttpStatus.@"200",
            .headers = headers,
            .body = body
        };
    }

    /// Creates a 201 CREATED response with no body
    pub fn created(allocator: Allocator) !Response {
        const headers = Header.init(allocator);
        const body = try allocator.alloc(u8, 0);
        return .{
            .allocator = allocator,
            .version = HttpVersion.@"HTTP/1.1",
            .code = HttpStatus.@"201",
            .headers = headers,
            .body = body
        };
    }

    /// Converts the Response struct into a properly formatted HTTP response string.
    pub fn toString(self: Response, allocator: Allocator) !ArrayList(u8) {
        var code_string: [3]u8 = undefined;
        _ = try std.fmt.bufPrint(&code_string, "{d}", .{self.code.code()});

        var buffer: ArrayList(u8) = .empty;

        // Status line
        try buffer.appendSlice(allocator, self.version.toString());
        try buffer.appendSlice(allocator, " ");
        try buffer.appendSlice(allocator, &code_string);
        try buffer.appendSlice(allocator, " ");
        try buffer.appendSlice(allocator, self.code.phrase());
        try buffer.appendSlice(allocator, "\r\n");

        // Headr
        var header_iter = self.headers.iterator();
        while (header_iter.next()) |entry| {
            const key = entry.key_ptr.*;
            const value = entry.value_ptr.*;
            try buffer.appendSlice(allocator, key);
            try buffer.appendSlice(allocator, ": ");
            try buffer.appendSlice(allocator, value);
            try buffer.appendSlice(allocator, "\r\n");
        }
        try buffer.appendSlice(allocator, "\r\n");
        try buffer.appendSlice(allocator, self.body);

        return buffer;
    }
};

/// Sends the given HTTP response string to the client over the provided connection stream.
/// You generally don't call this function by hand, it will be the job of the server
/// unless you implement the server of your own, and you want to send the response by yourself
pub fn sendResponse(io: std.Io, connection: Stream, rsp: []const u8) !void {
    var response_buffer: [1000]u8 = undefined;
    @memset(&response_buffer, 0);

    var writer = connection.writer(io, &response_buffer);
    var interface = &writer.interface;

    try interface.writeAll(rsp);
    try interface.flush();
}
