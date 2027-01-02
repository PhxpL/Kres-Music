import CoreGraphics
import Foundation
import Testing
@testable import KresUI

@MainActor
@Suite("Window Material Mode")
struct WindowMaterialModeTests {
    private func makeIsolatedDefaults() -> UserDefaults {
        let suiteName = "kres.tests.windowMaterial.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    @Test("Default mode is Chrome Glass when no preference is saved")
    func defaultIsChromeGlass() {
        let defaults = makeIsolatedDefaults()
        #expect(WindowMaterialMode.loadInitial(from: defaults) == .chromeGlass)
    }

    @Test("Migrates legacy translucentWindow=false to Solid")
    func migratesLegacyFalseToSolid() {
        let defaults = makeIsolatedDefaults()
        defaults.set(false, forKey: WindowMaterialMode.legacyTranslucentKey)
        #expect(WindowMaterialMode.loadInitial(from: defaults) == .solid)
    }

    @Test("Legacy translucentWindow=true defaults to Chrome Glass")
    func migratesLegacyTrueToChromeGlass() {
        let defaults = makeIsolatedDefaults()
        defaults.set(true, forKey: WindowMaterialMode.legacyTranslucentKey)
        #expect(WindowMaterialMode.loadInitial(from: defaults) == .chromeGlass)
    }

    @Test("Explicit persisted WindowMaterialMode overrides legacy flag")
    func explicitModeOverridesLegacy() {
        let defaults = makeIsolatedDefaults()
        defaults.set(false, forKey: WindowMaterialMode.legacyTranslucentKey)
        defaults.set(WindowMaterialMode.fullWindow.rawValue, forKey: WindowMaterialMode.storageKey)
        #expect(WindowMaterialMode.loadInitial(from: defaults) == .fullWindow)
    }

    @Test("Reduce Transparency and unavailable feature always force Solid")
    func reduceTransparencyAndUnavailableForceSolid() {
        for mode in WindowMaterialMode.allCases {
            #expect(mode.effectiveMode(
                reduceTransparency: true,
                batterySaver: false,
                isAppActive: true,
                smartAuto: false
            ) == .solid)
            #expect(mode.effectiveMode(
                reduceTransparency: false,
                batterySaver: false,
                isAppActive: true,
                smartAuto: false,
                isAvailable: false
            ) == .solid)
        }
    }

    @Test("Smart Auto downgrades Full Window when unfocused and all modes to Solid in Battery Saver")
    func smartAutoDowngrades() {
        #expect(WindowMaterialMode.fullWindow.effectiveMode(
            reduceTransparency: false,
            batterySaver: false,
            isAppActive: false,
            smartAuto: true
        ) == .chromeGlass)

        #expect(WindowMaterialMode.chromeGlass.effectiveMode(
            reduceTransparency: false,
            batterySaver: false,
            isAppActive: false,
            smartAuto: true
        ) == .chromeGlass)

        #expect(WindowMaterialMode.fullWindow.effectiveMode(
            reduceTransparency: false,
            batterySaver: true,
            isAppActive: true,
            smartAuto: true
        ) == .solid)

        #expect(WindowMaterialMode.chromeGlass.effectiveMode(
            reduceTransparency: false,
            batterySaver: true,
            isAppActive: true,
            smartAuto: true
        ) == .solid)

        #expect(WindowMaterialMode.fullWindow.effectiveMode(
            reduceTransparency: false,
            batterySaver: true,
            isAppActive: false,
            smartAuto: false
        ) == .fullWindow)
    }

    @Test("Chrome Glass requires non-opaque window but only blurs chrome regions")
    func windowBlurFlags() {
        #expect(!WindowMaterialMode.solid.requiresNonOpaqueWindow)
        #expect(!WindowMaterialMode.solid.usesFullWindowBlur)
        #expect(!WindowMaterialMode.solid.usesChromeOnlyBlur)

        #expect(WindowMaterialMode.chromeGlass.requiresNonOpaqueWindow)
        #expect(!WindowMaterialMode.chromeGlass.usesFullWindowBlur)
        #expect(WindowMaterialMode.chromeGlass.usesChromeOnlyBlur)

        #expect(WindowMaterialMode.fullWindow.requiresNonOpaqueWindow)
        #expect(WindowMaterialMode.fullWindow.usesFullWindowBlur)
        #expect(!WindowMaterialMode.fullWindow.usesChromeOnlyBlur)
    }

    @Test("TinyAmbientMeshTexture produces a 32x32 CGImage and caches by palette")
    func tinyMeshTextureDimensionsAndCache() {
        let image = TinyAmbientMeshTexture.makeCGImage(palette: .default)
        #expect(image != nil)
        #expect(image?.width == TinyAmbientMeshTexture.dimension)
        #expect(image?.height == TinyAmbientMeshTexture.dimension)
        #expect(TinyAmbientMeshTexture.dimension == 32)

        let cached1 = TinyAmbientMeshTexture.cachedImage(for: .default)
        let cached2 = TinyAmbientMeshTexture.cachedImage(for: .default)
        #expect(cached1 != nil)
        #expect(cached1 === cached2)
    }
}
