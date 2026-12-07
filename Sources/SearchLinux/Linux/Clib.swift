import Foundation
import Glibc

// Where the C library here and the C library on the Mac disagree about a
// signature rather than about what the function does.
//
// Everything under Core/ is the Mac's own source, linked in and not copied, so
// nothing in it may be bent to suit Linux. When a call in one of those files
// won't compile here only because glibc declares a function more strictly than
// Darwin does, the fix belongs on this side: a function of the same name,
// taking what the shared file passes, calling the real one.

/// `memmem`, taking addresses that may be nil, as Darwin's does.
///
/// Fuzzy.swift searches a buffer that can be empty, and the base address of an
/// empty buffer is nil. Darwin's memmem is declared with optional pointers, so
/// it passes them straight in; glibc's is not. An empty needle or haystack has
/// no match in it, which is what nil says here.
@inline(__always)
func memmem(_ haystack: UnsafeRawPointer?, _ haystackLength: Int,
            _ needle: UnsafeRawPointer?, _ needleLength: Int) -> UnsafeMutableRawPointer? {
    guard let haystack, let needle, haystackLength > 0, needleLength > 0 else { return nil }
    return Glibc.memmem(haystack, haystackLength, needle, needleLength)
}
