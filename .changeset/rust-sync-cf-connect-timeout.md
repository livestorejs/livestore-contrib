---
---

The Rust sync-cf client can bound how long a connect may take to open its WebSocket, so a server that never answers the upgrade does not hold it.
