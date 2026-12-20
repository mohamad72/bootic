# Single-photo fitting room implementation plan

**Goal** — From a saved garment, take one timed photo and show one generated still.
**Design** — Keep the Flutter shop and its local catalog. Use the existing online FASHN adapter with explicit disclosure on the shutter. No inference runs on preview frames. Use the front lens when available, a five-second cancelable countdown, and a gallery option. Keep the web landmark lab on its own branch.
**Review focus** — No camera before opening it, no request before consent, no stale result after cancellation, no extra catalog uploads, no personal photos in the catalog.
- [x] Cover gallery, camera, selected garment, interruption, retry and comparison in Flutter tests.
- [x] Connect camera preview, countdown and cleanup in lib/photo_tryon. Limit uploads to one garment and one normalized photo.
- [x] Connect the two tabs, quick registration and result view. Verify flutter test, analyze and build web from apps/store_app.
