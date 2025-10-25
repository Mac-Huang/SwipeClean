# SwipeClean

SwipeClean is a SwiftUI-first iOS app that lets you prune your photo library with Tinder-style gestures. The current build targets iOS 15.1+ and focuses on safe, on-device cleanup: swipe review, delete queueing, trash review, and a celebratory summary after deletion. Smart helpers (duplicates detection and big-file sorting), the debug panel, and all analytics live entirely offline.

## Highlights

- **Architecture** – MVVM with lightweight feature directories (`Features/SwipeDeck`, `Features/TrashReview`, `Features/Duplicates`, `Features/BigFiles`, etc.) and a shared `AppEnvironment` that wires repositories, stores, and debug flags.
- **PhotoKit integration** – `PhotoLibraryRepository` wraps `PHCachingImageManager`, performs filtered fetches, batches deletions, preheats images, and estimates reclaimed storage using `PHAssetResource` metadata.
- **Queue-first safety** – Swiping down or tapping the delete CTA only queues assets; actual deletion happens in Trash Review via `PHPhotoLibrary.performChanges`, mirroring the system “Recently Deleted” behaviour.
- **Smart helpers** – Free near-duplicate clustering (Vision-backed feature prints + blur heuristics) and big-file sorting ship out of the box. Both helpers feed the same delete queue, so confirmation still happens in Trash Review.
- **Performance** – Uses `PHCachingImageManager` to prefetch upcoming cards (~20 ahead), cancels image tasks on fast swipes, and keeps gesture handling smooth even on large libraries.
- **Localization-ready** – All UI copy is in a `Localizable.xcstrings` catalog with Base English values. Adding new locales only requires updating the catalog.
- **Debug tooling** – A simulator-friendly debug panel can load the bundled sample library, toggle limited-access mode, and simulate iCloud-only placeholders without touching the real photo library.

## Project Layout

```
SwipeClean/
├── App/                  # Core scene setup, environment wiring, tab navigation
├── Core/
│   ├── Model/            # Asset/filter/user models
│   ├── Persistence/      # Delete queue + preferences stores
│   ├── Services/         # PhotoKit repository + helper engines
│   └── Utilities/        # Haptics, logging, app info helpers
├── Features/
│   ├── SwipeDeck/        # Tinder-style deck, gestures, zoomable asset view
│   ├── TrashReview/      # Delete queue grid + summary screen
│   ├── Duplicates/       # Near-duplicate helper UI
│   ├── BigFiles/         # Large asset helper UI
│   ├── Stats/            # Lifetime stats cards (chart placeholder)
│   ├── Settings/         # Toggles, auto-advance, debug access
│   └── DebugPanel/       # Simulator tooling
├── Resources/Strings/    # Localizable.xcstrings catalog (Base)
└── Samples/              # Mock repository + sample metadata
```

## Pricing

SwipeClean is **totally free**. Everything happens locally on your device—no subscriptions, no feature gating, and no data leaves your phone.

## Smart Helpers

- **Near duplicates** – Vision feature prints + histogram heuristics cluster similar photos taken in the same window. The UI highlights a “keep” candidate (favouring sharp, high-resolution, favourite assets) and queues the rest with a single tap.
- **Big files** – Surfaces the largest photos/videos (via `PHAssetResource` sizes) so you reclaim space quickly. The helper preselects items but still routes through Trash Review for confirmation.
- Both helpers respect Photos limited-access mode, iCloud placeholders, and haptics preferences. They feed the shared delete queue so the same “Delete X items” flow applies.

## Debug Panel

- Accessible via Settings ▸ Debug Panel in DEBUG builds (or a triple-tap on the app title).
- Load the bundled `SampleLibrary.json`, simulate limited Photos access, toggle iCloud-only placeholders, and stress test with a “large library” mode—all without touching a user’s real assets.

## Building & Running

1. Open `SwipeClean.xcodeproj` in Xcode 15.4 or newer.
2. Ensure the signing team (`S3QSL7JVL9` placeholder) is replaced with your own for device testing.
3. Target iOS 15.1+ simulator or device. The project builds with `xcodebuild -scheme SwipeClean -destination 'generic/platform=iOS' build`.
4. On first launch the app requests **Photos** read/write access. The Info.plist strings explain the queue-first safety model. Limited access surfaces an inline “Manage access” CTA that opens the system picker.

### Simulator & UI Testing Notes

- The app detects the `--swipeclean-ui-tests` launch argument and swaps in `MockPhotoLibraryRepository` so UI tests can exercise flows without a real library. Adding `--swipeclean-authorized` skips the permission gate.
- The debug panel’s sample loader feeds the mock repository, enabling previews and UI automation to run entirely offline.

## Gestures & Controls

- **Swipe right / left** – Advance or go back in the deck without side effects.
- **Swipe down** – Queue the current asset for deletion (undo banner + haptics when enabled).
- **Swipe up** – Favorite the current asset when favorites are enabled; otherwise keep it in the deck.
- **Double-tap** – Toggle keep/delete status quickly.
- **Tap** – Toggle full-screen zoom with pinch/drag gesture support.
- **Toolbar / Buttons** – Accessible alternatives for keep/delete/favorite and quick access to Smart Helpers.

## Deletion Flow

1. Swipes populate an in-memory + persisted delete queue.
2. Trash Review lets users deselect via grid view and confirms deletion with contextual copy.
3. Deletions are batched in `PHPhotoLibrary.performChanges` and land in Recently Deleted.
4. The summary screen estimates storage savings, plays a haptic reward, and now offers a share sheet.

## Debug & Simulation

- “Limited Photos access” and “iCloud placeholder” toggles in the debug panel surface the same UI guidance the main app uses.
- The large-library toggle duplicates mock assets to stress-test prefetching and queue performance.

## Testing

- Unit tests cover the delete queue persistence, preferences, smart helper engines, and debug toggles using the mock repository.
- UI tests drive the permission gate, smart helper queueing, and the post-delete summary on a simulator preloaded with the sample library.
- A single simulator run can execute the UI-only configuration with `xcodebuild test -scheme SwipeClean -destination 'platform=iOS Simulator,name=iPhone 17' -parallel-testing-enabled NO -testPlan ci-all -only-test-configuration UIOnly`.
- The full CI split (build → unit → UI) is mirrored locally by `bash scripts/ci-run.sh`, which provisions a fresh iPhone 17 simulator, power-cycles between phases, and runs both suites serially.

## Deterministic Testing

- Synthetic fixtures live in `Samples/SampleLibrary.json` and `Samples/README-fixtures.md`; clusters A/B/C cover brightness, crop/rotation, and text-overlay deltas so distance thresholds remain stable.
- `MockPhotoLibraryRepository.deterministic` seeds helper data with `DeterministicGenerator(seed: 42)` and exposes counts via `@TestConfig` properties (`helpers.duplicates.clusters`, `helpers.bigfiles.items`).
- Tests and UITests rely on fixed accessibility identifiers (`duplicates.cluster.N`, `action.queueSelected`, `perm.limitedBadge`, etc.) and launch with `--use-mock deterministic --mock-permission ...` to ensure consistent environments.
- Random tie-breakers (e.g., sample creation dates) use `DeterministicRNG(seed: 42)` so repeated runs yield identical ordering during clustering assertions.

## Debugging & Crash Capture

- `bash scripts/run-debug.sh` boots a clean iPhone 17 simulator, runs a Debug build with `--use-mock deterministic --factory-reset`, and streams structured logs to `debug/log.txt`. If the app crashes, the latest `.ips` is copied to `debug/last-crash.ips`.
- `bash scripts/symbolicate.sh` locates the most recent Debug build products, symbolicates `debug/last-crash.ips`, and writes the result to `debug/last-crash.symbolicated.txt` for sharing.
- Both scripts respect `SWC_FAKE_NOW=2025-10-23T12:00:00Z` so helper counts and filters stay reproducible across launches.

## TODO Roadmap

- Refine near-duplicate scoring with sharper blur metrics and per-cluster tuning controls.
- Add charting to the Stats tab (weekly/monthly cleanup trend).
- Expand the debug panel with network/offline toggles and additional mock asset sets (screenshots, receipts, etc.).
- Integrate richer accessibility affordances (rotor actions for queue/keep, spoken feedback for helper results).

## Building With Confidence

- `xcodebuild` succeeds for the application target (`generic/platform=iOS`).
- Persistence and helper unit tests validate queue toggling, stats accumulation, duplicate clustering heuristics, and big-file ordering.
- UI automation exercises the helper → queue → trash → summary loop using the mock repository.
