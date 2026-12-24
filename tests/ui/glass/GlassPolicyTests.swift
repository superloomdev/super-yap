//
//  GlassPolicyTests.swift
//  Glass module tests.
//

@testable import SuperYap
import Testing

struct ResolveCase: Sendable {

    let isGlassAvailable: Bool
    let reduceTransparency: Bool
    let forceFallback: Bool
    let expected: GlassMaterial

}

struct GlassPolicyTests {

    @Test(
        "glass only when available, transparency off, and not forced",
        arguments: [
            ResolveCase(isGlassAvailable: true, reduceTransparency: false, forceFallback: false, expected: .glass),
            ResolveCase(isGlassAvailable: true, reduceTransparency: false, forceFallback: true, expected: .fallback),
            ResolveCase(isGlassAvailable: true, reduceTransparency: true, forceFallback: false, expected: .fallback),
            ResolveCase(isGlassAvailable: true, reduceTransparency: true, forceFallback: true, expected: .fallback),
            ResolveCase(isGlassAvailable: false, reduceTransparency: false, forceFallback: false, expected: .fallback),
            ResolveCase(isGlassAvailable: false, reduceTransparency: false, forceFallback: true, expected: .fallback),
            ResolveCase(isGlassAvailable: false, reduceTransparency: true, forceFallback: false, expected: .fallback),
            ResolveCase(isGlassAvailable: false, reduceTransparency: true, forceFallback: true, expected: .fallback)
        ]
    )
    func resolve(entry: ResolveCase) {
        #expect(
            GlassPolicy.resolve(
                isGlassAvailable: entry.isGlassAvailable,
                reduceTransparency: entry.reduceTransparency,
                forceFallback: entry.forceFallback
            ) == entry.expected
        )
    }

}
