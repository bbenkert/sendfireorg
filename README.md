# SendFire

SendFire is a prayer and mission platform rebuilt from the original Laravel application into Elixir/Phoenix. It connects supporters with missionaries through prayer requests, updates, follows, direct messaging, and organization-based missionary approval workflows.

## What was converted

This Phoenix application preserves the public pages, layout, visual design, content, navigation, forms, user flows, database-backed features, authentication behavior, admin behavior, and missionary/prayer/ministry functionality from the original Laravel app.

### Features

- **Public site**: home, about, how it works, missionaries directory, prayer requests, contact, privacy/terms, error pages
- **Authentication**: registration, login/logout, email verification, password reset, remember-me sessions
- **Roles**: supporter, missionary, organization admin, platform admin
- **Missionary profiles**: bio, location, organization, safety mode (public/limited/private), social links, profile preview
- **Prayer requests**: create, edit, publish, close, pray action, visibility based on safety mode
- **Missionary updates**: publish updates to followers
- **Follows**: follow/unfollow missionaries, supporter feed
- **Messaging**: conversations and messages between users, with star, archive, and read status
- **Notifications**: in-app notification feed
- **Admin**: user management, organization approval, missionary approval, prayer request moderation, platform stats
- **Organizations**: missionary-sending organizations with approval workflow

## Tech stack

- **Elixir** 1.18.4
- **Erlang/OTP** 28
- **Phoenix** 1.8.9
- **Phoenix LiveView** (available; the port uses controller-based dead views with HEEx templates)
- **Ecto** with **SQLite3** (`ecto_sqlite3`)
- **Tailwind CSS** v4
- **bcrypt_elixir** for password hashing
- **Swoosh** for email delivery (local mailbox in development)

## Getting started

### Requirements

- Elixir 1.18+
- Erlang/OTP 28+
- SQLite3 development libraries

### Install dependencies and setup

```bash
cd phoenix-app
mix setup
```

This installs dependencies, creates the SQLite database, runs migrations, and seeds demo data.

### Start the server

```bash
mix phx.server
```

Or inside IEx:

```bash
iex -S mix phx.server
```

Visit [`localhost:4000`](http://localhost:4000).

### Demo accounts

After running seeds (`mix run priv/repo/seeds.exs` is included in `mix setup`):

| Role               | Email                     | Password   |
| ------------------ | ------------------------- | ---------- |
| Admin              | `admin@sendfire.org`      | `password` |
| Supporter          | `supporter@sendfire.org`  | `password` |
| Missionary         | `missionary@sendfire.org` | `password` |
| Organization admin | `org@sendfire.org`        | `password` |

## Development

### Run tests

```bash
mix test
```

### Run linting and formatting

```bash
mix format
mix credo
```

### Reset the database

```bash
mix ecto.reset
```

## Project structure

- `lib/sendfire/` — Domain contexts and schemas
  - `accounts.ex` — users, organizations, authentication tokens, email notifications
  - `missions.ex` — missionary profiles, missionary updates, directory, stats
  - `prayers.ex` — prayer requests and prayer actions
  - `social.ex` — follows
  - `messaging.ex` — conversations and messages
  - `notifications.ex` — in-app notifications and email logs
- `lib/sendfire_web/` — Web layer
  - `controllers/` — controllers and HEEx templates
  - `controllers/admin/` — admin controllers and templates
  - `router.ex` — routes
  - `user_auth.ex` — authentication plugs and helpers
  - `components/` — layouts and core components
- `assets/` — CSS, JS, and static assets
- `priv/repo/` — migrations and seeds
- `test/` — context and controller tests

## Notes and known limitations

- This is a feature-for-feature port of the Laravel application. Some internals differ idiomatically (contexts instead of models, HEEx instead of Blade, session-based auth instead of Laravel Sanctum).
- Email is delivered to the local mailbox in development (`/dev/mailbox`).
- Real-time features from the original app are implemented as traditional request/response flows in this port.
- Some advanced Laravel-specific packages and behaviors may not have exact equivalents.

## Learn more

- [Phoenix website](https://www.phoenixframework.org/)
- [Phoenix guides](https://phoenix.hexdocs.pm/overview.html)
- [Phoenix documentation](https://hexdocs.pm/phoenix)
- [Elixir Forum](https://elixirforum.com/c/phoenix-forum)
