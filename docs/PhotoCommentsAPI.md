# Photo comments API contract

The iOS comments screen uses these authenticated endpoints. Their server
implementation is in the sibling `ktp-api` repository. Apply its
`1794000000000_add-photo-comments.sql` migration before deploying the routes.

| Action | Request | Response |
| --- | --- | --- |
| List | `GET /photos/{photoId}/comments` | Array of comments, or `{ "comments": [...] }` |
| Post | `POST /photos/{photoId}/comments` with JSON `{ "body": "..." }` | Created comment, or `{ "comment": {...} }` |
| Delete own comment | `DELETE /photos/{photoId}/comments/{commentId}` | Any successful 2xx response |

Each comment includes `id`, `photo_id`, `author_id`, `author_name`, `body`, and
an ISO 8601 `created_at`. The server derives the author from the access token,
rejects empty or oversized comments, checks album visibility, and permits
deletion only by the author or eboard.
