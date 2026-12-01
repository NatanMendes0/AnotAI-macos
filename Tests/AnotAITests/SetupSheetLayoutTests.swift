import Testing
import Foundation
@testable import AnotAI

@Suite struct SetupSheetLayoutTests {
    @Test func normalSheetHasRoomForThePermissionChecklist() {
        let size = SetupSheetLayout.size(scale: 1, available: CGSize(width: 1655, height: 1000))
        #expect(size.width == 560)
        #expect(size.height == 560)
    }

    @Test func enlargedSheetFitsTheScreenAndKeepsScrollableContent() {
        let size = SetupSheetLayout.size(scale: 2, available: CGSize(width: 1024, height: 700))
        #expect(size.width == 780)
        #expect(size.height == 595)
    }

    @Test func smallScreenConstrainsBothDimensions() {
        let size = SetupSheetLayout.size(scale: 2, available: CGSize(width: 700, height: 500))
        #expect(size.width == 630)
        #expect(size.height == 425)
    }
}
