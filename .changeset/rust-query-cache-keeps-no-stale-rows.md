---
---

The Rust client's query cache keeps a select's rows only where no write invalidated the cache since the select began, so a write on another thread between a select and the keep of its rows no longer leaves those rows in the cache, stale, until the next write to their tables.
