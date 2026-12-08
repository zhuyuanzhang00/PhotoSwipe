import XCTest

/// Exercises pinch-to-zoom on the current PhotoSwipe card.
///
/// Preconditions (see `.cursor/skills/verify-photoswipe/SKILL.md`):
/// 1. Photos access granted: `xcrun simctl privacy <udid> grant photos JZ.PhotoSwipe`
/// 2. At least two library images whose creation month/day match today (On This Day)
final class PinchToZoomUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testPinchZoomBlocksSwipe() throws {
        let app = XCUIApplication()
        app.launch()

        let loading = app.otherElements["loading-photos"]
        if loading.exists {
            XCTAssertTrue(loading.waitForNonExistence(timeout: 30), "Timed out waiting for photo access / On This Day load")
        }

        if app.otherElements["permission-denied"].waitForExistence(timeout: 2) {
            XCTFail("Photos access is denied. Grant with: xcrun simctl privacy <udid> grant photos-add JZ.PhotoSwipe && xcrun simctl privacy <udid> grant photos JZ.PhotoSwipe")
            return
        }

        if app.otherElements["end-of-queue"].waitForExistence(timeout: 2) {
            XCTFail("On This Day queue is empty. Seed the simulator library with images dated today (`xcrun simctl addmedia`) and pick that day in the calendar.")
            return
        }

        let card = app.otherElements["current-photo-card"]
        XCTAssertTrue(card.waitForExistence(timeout: 20), "Current photo card never appeared")

        let photo = zoomablePhoto(in: app)
        XCTAssertTrue(photo.waitForExistence(timeout: 10), "Zoomable photo handle never appeared")

        let progress = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", #"\d+ of \d+ photos"#)).firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 5), "Progress label (N of M photos) missing")
        let progressBefore = progress.label

        attachScreenshot(named: "01-fit-1x")

        photo.pinch(withScale: 4.0, velocity: 2.0)
        XCTAssertTrue(photo.waitForExistence(timeout: 2))
        attachScreenshot(named: "02-zoomed")

        photo.swipeLeft()
        XCTAssertEqual(
            progress.label,
            progressBefore,
            "Swipe keep/delete must stay blocked while the photo is zoomed (progress should not change)"
        )
        XCTAssertTrue(card.exists, "Current card should still be on the deck while zoomed")
        XCTAssertFalse(app.otherElements["end-of-queue"].exists)
        XCTAssertFalse(app.otherElements["review-deletion"].exists)

        photo.pinch(withScale: 0.15, velocity: -2.0)
        XCTAssertTrue(photo.waitForExistence(timeout: 2))
        attachScreenshot(named: "03-back-to-fit")

        photo.swipeLeft()

        let leftDeck = progress.label != progressBefore
        let reachedReview = app.otherElements["review-deletion"].waitForExistence(timeout: 4)
        let reachedEnd = app.otherElements["end-of-queue"].waitForExistence(timeout: 1)
        XCTAssertTrue(
            leftDeck || reachedReview || reachedEnd,
            "At 1x, a left swipe should delete/advance the current card"
        )
        attachScreenshot(named: "04-after-swipe-at-1x")
    }

    @MainActor
    private func zoomablePhoto(in app: XCUIApplication) -> XCUIElement {
        let scroll = app.scrollViews["zoomable-photo"]
        if scroll.exists { return scroll }
        let other = app.otherElements["zoomable-photo"]
        if other.exists { return other }
        let image = app.images["zoomable-photo-image"]
        if image.exists { return image }
        return app.otherElements["current-photo-card"]
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
