import Testing

@testable import Tinycast

extension LauncherSuite {
    @Suite("Favorites")
    struct FavoritesTests {
        @Test(
            arguments: [
                (18, 0, "1"), (19, 1, "2"), (20, 2, "3"), (21, 3, "4"), (23, 4, "5"),
                (22, 5, "6"), (26, 6, "7"), (28, 7, "8"), (25, 8, "9"), (29, 9, "0")
            ] as [(UInt16, Int, Character)])
        func physicalKeySelectsTheSlotWithItsDigit(_ keyCode: UInt16, _ index: Int, _ digit: Character) {
            #expect(FavoriteSlots.index(forKeyCode: keyCode) == index)
            #expect(FavoriteSlots.digit(at: index) == digit)
        }

        @Test func anEmptyQueryNumbersOnlyTheFavorites() {
            #expect(FavoriteSlots.reachable(favorites: 3, results: 12, queryIsEmpty: true) == 3)
            #expect(FavoriteSlots.reachable(favorites: 0, results: 12, queryIsEmpty: true) == 0)
        }

        @Test func smartSuggestionsTakeTheFirstSlotsWhileTheListShowsThem() {
            #expect(FavoriteSlots.predictions(2, isListVisible: true) == 2)
            #expect(FavoriteSlots.predictions(2, isListVisible: false) == 0)
            let slots = FavoriteSlots.reachable(predictions: 2, favorites: 3, results: 12, queryIsEmpty: true)
            #expect(slots == 5)
            #expect(FavoriteSlots.reachable(predictions: 2, favorites: 9, results: 0, queryIsEmpty: true) == 10)
        }

        @Test func aTypedQueryNumbersTheFirstTenResults() {
            #expect(FavoriteSlots.reachable(favorites: 3, results: 4, queryIsEmpty: false) == 4)
            #expect(FavoriteSlots.reachable(favorites: 0, results: 25, queryIsEmpty: false) == 10)
        }

        @Test func unknownKeyHasNoSlot() {
            #expect(FavoriteSlots.index(forKeyCode: 0) == nil)
        }

        @Test(arguments: [-1, 10])
        func outOfRangeSlotsHaveNoDigit(_ index: Int) {
            #expect(FavoriteSlots.digit(at: index) == nil)
        }
    }
}
