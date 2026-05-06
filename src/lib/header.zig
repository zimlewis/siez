const std = @import("std");

const Allocator = std.mem.Allocator;
const ArrayList = std.ArrayList;

const Self = @This();

map: std.hash_map.StringHashMap([]const u8),

pub fn init(allocator: Allocator) Self {
    const map = std.hash_map.StringHashMap([]const u8).init(allocator);
    return .{
        .map = map
    };
}

pub fn deinit(self: *Self) void {
    self.map.deinit();
}

pub fn get(self: Self, key: []const u8) ?[]const u8 {
    return self.map.get(key);
}

pub fn put(self: *Self, key: []const u8, value: []const u8) Allocator.Error!void {
    return self.map.put(key, value);
}

pub fn iterator(self: *const Self) std.hash_map.StringHashMap([]const u8).Iterator {
    return self.map.iterator();
}

/// If ```allocate``` was true, the items on the list point to its own value
/// the caller have the responsibility to free the items on the list, and the list itself
/// If it was false, it will be pointer to the header's value and will be freed when the header deinit
pub fn acceptEncoding(self: *const Self, allocator: Allocator, allocate: bool) Allocator.Error!ArrayList([]const u8) {
    var array = ArrayList([]const u8).empty;
    const header_value = self.map.get("Accept-Encoding") orelse return array;
    var header_iter = std.mem.splitAny(u8, header_value, ",");

    while (header_iter.next()) |encoding| {
        if (allocate) {
            try array.append(allocator, try allocator.dupe(u8, encoding));
        }
        else {
            try array.append(allocator, encoding);
        }
    }

    return array;
}

pub fn setContentLength(self: *Self, length: usize) Allocator.Error!void {
    const allocator = self.map.allocator;
    const length_str = try std.fmt.allocPrint(allocator, "{}", .{length});
    try self.put(
        try allocator.dupe(u8, "Content-Length"), 
        length_str
    );
}
