# Home and Community API Design

This contract separates member status updates from staff-authored Community posts. It is provider-neutral so the app can be connected after a hosting and authentication provider is selected.

## Trust and access rules

- Require an authenticated account for feed access and mutations.
- Determine member identity and staff permissions from verified server-side token claims. Never trust a client-supplied role, author ID, expiry, or timestamp.
- All authenticated members may read current status updates and Community posts.
- A member may create and delete only their own status updates.
- Only staff members with the `community.publish` permission may create or delete Community posts.
- Validate all content and media on the server. Store media in private object storage and serve it through authorized or expiring URLs.

## Data model

`status_updates`

| Field | Type | Rule |
| --- | --- | --- |
| `id` | UUID | Server-generated primary key |
| `author_id` | UUID | Authenticated account foreign key |
| `body` | text | Optional when media exists; maximum 500 characters |
| `media_key` | text | Optional object-storage key |
| `media_type` | nullable enum | `image` or `video`; null if there is no media |
| `created_at` | timestamptz | Server-generated |
| `expires_at` | timestamptz | Server-generated as `created_at + 24 hours` |

`community_posts`

| Field | Type | Rule |
| --- | --- | --- |
| `id` | UUID | Server-generated primary key |
| `author_id` | UUID | Authenticated staff account foreign key |
| `title` | text | Optional; maximum 160 characters |
| `body` | text | Required; maximum 5,000 characters |
| `media_key` | text | Optional object-storage key |
| `media_type` | nullable enum | `image` or `video`; null if there is no media |
| `created_at` | timestamptz | Server-generated |
| `updated_at` | timestamptz | Server-generated |

Add indexes on `status_updates(expires_at)` and on each content table's `created_at`. Queries must exclude expired statuses with `expires_at > now()`. A scheduled cleanup job may delete expired rows; correctness must not depend on that job running on time.

Market trends and disease advisories should be served from staff-published records or verified market data, not bundled sample values.

## Endpoints

- `GET /v1/home/feed?region=<region>&cursor=<cursor>` returns current status updates, staff Community posts, current market trends, and active disease advisories. It returns no seeded/sample content.
- `POST /v1/status-updates` creates a member status. Accepts `body` and/or a previously uploaded `media_key`; the server sets the author and 24-hour expiry.
- `DELETE /v1/status-updates/{id}` deletes the caller's own status.
- `GET /v1/community-posts?region=<region>&cursor=<cursor>` returns staff-authored Community posts.
- `POST /v1/community-posts` creates a Community post only when the verified staff claim includes `community.publish`.
- `DELETE /v1/community-posts/{id}` requires the author's staff permission or a moderation permission.
- `POST /v1/media/upload-url` returns a short-lived upload URL for an authenticated member or staff user. Enforce file type and size limits at upload and completion.

Responses include stable IDs, server timestamps, author display data, pagination cursors, and media type/URL where applicable. Mutations return the canonical saved record.

## Hosting prerequisites

The current application has no production content API or account authentication; its app data is browser-local. Before connecting these endpoints, select a hosting provider, database, object storage, and authentication provider, then configure the app API URL and verified role claims. The current local UI must not be presented as a shared production feed until that integration is deployed.
