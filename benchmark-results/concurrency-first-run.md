# First concurrency run cancelled

Run 53032383439, job 164211735735. Both versions authenticated nine sessions across three accounts. The 3.0.0 requests repeatedly timed out after 90s; 4.0 rounds emitted no failures before cancellation. Numerical data not retained because the test was cancelled; no throughput claims. Archive digest edbd12e9155575adae79762a64a6d786442482a90d95d87341adda309d1001ca; artifact contains transient synthetic session pages and is not copied into Git. Relevant logs below.

```
2026-12-31T20:23:54.6694006Z 3.0.0: 9 verified independent sessions, three accounts
2026-12-31T20:23:59.1255365Z 4.0.0-dev: 9 verified independent sessions, three accounts
2026-12-31T20:25:29.7708124Z FAILED {'version': '3.0.0', 'workers': 1, 'kind': 'upload', 'sample': -1, 'error': 'curl 28: curl: (28) Operation timed out after 90001 milliseconds with 0 bytes received'}
2026-12-31T20:25:30.5282566Z 1 workers; upload; round -1
2026-12-31T20:27:00.5877102Z FAILED {'version': '3.0.0', 'workers': 1, 'kind': 'upload', 'sample': 0, 'error': 'curl 28: curl: (28) Operation timed out after 90002 milliseconds with 0 bytes received'}
2026-12-31T20:27:01.3424381Z 1 workers; upload; round 0
2026-12-31T20:28:32.1936984Z FAILED {'version': '3.0.0', 'workers': 1, 'kind': 'upload', 'sample': 1, 'error': 'curl 28: curl: (28) Operation timed out after 90002 milliseconds with 0 bytes received'}
2026-12-31T20:28:32.1938028Z 1 workers; upload; round 1
2026-12-31T20:30:02.5150909Z FAILED {'version': '3.0.0', 'workers': 1, 'kind': 'upload', 'sample': 2, 'error': 'curl 28: curl: (28) Operation timed out after 90001 milliseconds with 0 bytes received'}
2026-12-31T20:30:03.2666889Z 1 workers; upload; round 2
2026-12-31T20:31:33.2918608Z FAILED {'version': '3.0.0', 'workers': 1, 'kind': 'upload', 'sample': 3, 'error': 'curl 28: curl: (28) Operation timed out after 90001 milliseconds with 0 bytes received'}
2026-12-31T20:31:33.9623056Z 1 workers; upload; round 3
2026-12-31T20:33:04.6067689Z FAILED {'version': '3.0.0', 'workers': 1, 'kind': 'upload', 'sample': 4, 'error': 'curl 28: curl: (28) Operation timed out after 90002 milliseconds with 0 bytes received'}
2026-12-31T20:33:04.6070455Z 1 workers; upload; round 4
2026-12-31T20:34:34.6318763Z FAILED {'version': '3.0.0', 'workers': 1, 'kind': 'download', 'sample': -1, 'error': 'curl 28: curl: (28) Operation timed out after 90002 milliseconds with 0 bytes received'}
2026-12-31T20:34:35.1299013Z 1 workers; download; round -1
2026-12-31T20:36:05.6922203Z FAILED {'version': '3.0.0', 'workers': 1, 'kind': 'download', 'sample': 0, 'error': 'curl 28: curl: (28) Operation timed out after 90002 milliseconds with 0 bytes received'}
2026-12-31T20:36:05.6923343Z 1 workers; download; round 0
2026-12-31T20:37:36.2141672Z FAILED {'version': '3.0.0', 'workers': 1, 'kind': 'download', 'sample': 1, 'error': 'curl 28: curl: (28) Operation timed out after 90001 milliseconds with 0 bytes received'}
2026-12-31T20:37:36.2142564Z 1 workers; download; round 1
2026-12-31T20:39:06.7588764Z FAILED {'version': '3.0.0', 'workers': 1, 'kind': 'download', 'sample': 2, 'error': 'curl 28: curl: (28) Operation timed out after 90002 milliseconds with 0 bytes received'}
2026-12-31T20:39:06.7589879Z 1 workers; download; round 2
2026-12-31T20:40:37.3159134Z FAILED {'version': '3.0.0', 'workers': 1, 'kind': 'download', 'sample': 3, 'error': 'curl 28: curl: (28) Operation timed out after 90002 milliseconds with 0 bytes received'}
2026-12-31T20:40:37.3161358Z 1 workers; download; round 3
2026-12-31T20:42:07.3412908Z FAILED {'version': '3.0.0', 'workers': 1, 'kind': 'download', 'sample': 4, 'error': 'curl 28: curl: (28) Operation timed out after 90002 milliseconds with 0 bytes received'}
2026-12-31T20:42:07.8848186Z 1 workers; download; round 4
2026-12-31T20:43:37.9143574Z FAILED {'version': '3.0.0', 'workers': 4, 'kind': 'upload', 'sample': -1, 'error': 'curl 28: curl: (28) Operation timed out after 90002 milliseconds with 0 bytes received'}
2026-12-31T20:43:39.7871056Z 4 workers; upload; round -1
2026-12-31T20:45:11.5956422Z FAILED {'version': '3.0.0', 'workers': 4, 'kind': 'upload', 'sample': 0, 'error': 'curl 28: curl: (28) Operation timed out after 90001 milliseconds with 0 bytes received'}
2026-12-31T20:45:11.5957420Z 4 workers; upload; round 0
2026-12-31T20:46:41.6253273Z FAILED {'version': '3.0.0', 'workers': 4, 'kind': 'upload', 'sample': 1, 'error': 'curl 28: curl: (28) Operation timed out after 90002 milliseconds with 0 bytes received'}
2026-12-31T20:46:43.4478724Z 4 workers; upload; round 1
2026-12-31T20:48:15.1873058Z FAILED {'version': '3.0.0', 'workers': 4, 'kind': 'upload', 'sample': 2, 'error': 'curl 28: curl: (28) Operation timed out after 90002 milliseconds with 0 bytes received'}
2026-12-31T20:48:15.1874989Z 4 workers; upload; round 2
2026-12-31T20:49:46.7934314Z FAILED {'version': '3.0.0', 'workers': 4, 'kind': 'upload', 'sample': 3, 'error': 'curl 28: curl: (28) Operation timed out after 90002 milliseconds with 0 bytes received'}
2026-12-31T20:49:46.7935248Z 4 workers; upload; round 3
2026-12-31T20:50:51.0890095Z ##[error]The operation was canceled.
```
