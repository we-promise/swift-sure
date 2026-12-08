# Sure behind a sign-in gateway

For self-hosters who put Sure behind a forward-auth proxy: Authelia,
Authentik, oauth2-proxy, Cloudflare Access, or nginx `auth_request`, Traefik
ForwardAuth or Caddy `forward_auth` in front of one of these.

## Why the app is blocked

A gateway lets a request through when it carries the gateway's session
cookie. A browser has that cookie once you have signed in to the gateway. The
app's own requests do not have it: they are not made by a browser, and iOS
does not share Safari's cookies with them. The gateway therefore answers the
app with a redirect to its login page, or with the page itself, and Sure never
sees the request.

The app recognises those answers and says "Your server is behind a sign-in
gateway that blocks the app" instead of a generic failure. It cannot get past
the gateway itself, so the gateway has to let the app's requests through.

## What to leave outside the gateway

Leave these paths outside the gateway and keep the rest behind it:

| Path | Used for |
| --- | --- |
| `/api/v1/*` | Everything the app reads and writes, password sign-in, sign-up, token refresh, the single sign-on exchange and Wallet uploads |
| `/register` | Passkey sign-in: registering the app as an OAuth client |
| `/oauth/token`, `/oauth/revoke` | Passkey sign-in: getting, renewing and revoking tokens |

These can stay behind the gateway, because they open in a sign-in window
that shares Safari's cookies:

| Path | Used for |
| --- | --- |
| `/oauth/authorize` | The passkey sign-in page |
| `/auth/mobile/*` and your providers' `/auth/*` routes | Single sign-on with Google, Apple, Authentik and others |

Sure still guards the paths you open: each needs a password, a token or an API
key, with Sure's two-factor check and rate limits. What you lose on them is
the gateway's own second factor, not authentication.

A gateway that accepts a fixed token in a header (a Cloudflare Access service
token, a shared secret checked by the proxy) cannot be used yet: the app has
no setting for custom headers.

## Examples

Replace `sure.example.com` with your Sure address and `sure:3000` with where
Sure listens. Each example keeps your existing gateway for everything else.

### Authelia

The simplest place is Authelia's access control, whichever proxy sits in
front of it. Rules are read in order, so the bypass comes first:

```yaml
access_control:
  rules:
    - domain: sure.example.com
      resources:
        - '^/api/v1/.*$'
        - '^/register$'
        - '^/oauth/(token|revoke)$'
      policy: bypass
    - domain: sure.example.com
      policy: two_factor
```

### nginx with `auth_request`

Give the app's paths their own locations without `auth_request`:

```nginx
location /api/v1/ {
  proxy_pass http://sure:3000;
  include proxy_params;
}

location ~ ^/(register|oauth/token|oauth/revoke)$ {
  proxy_pass http://sure:3000;
  include proxy_params;
}

location / {
  auth_request /internal/authelia/authz;
  # … the rest of your gateway configuration …
  proxy_pass http://sure:3000;
  include proxy_params;
}
```

### Traefik with ForwardAuth

Add a second router for the app's paths, without the auth middleware and at a
higher priority than the main one:

```yaml
http:
  routers:
    sure-app:
      rule: >-
        Host(`sure.example.com`) && (PathPrefix(`/api/v1/`)
        || Path(`/register`) || Path(`/oauth/token`) || Path(`/oauth/revoke`))
      priority: 100
      service: sure
    sure:
      rule: Host(`sure.example.com`)
      middlewares: [authelia]
      service: sure
```

### Caddy with `forward_auth`

```caddy
sure.example.com {
  @app path /api/v1/* /register /oauth/token /oauth/revoke
  handle @app {
    reverse_proxy sure:3000
  }
  handle {
    forward_auth authelia:9091 {
      uri /api/authz/forward-auth
      copy_headers Remote-User Remote-Groups Remote-Email Remote-Name
    }
    reverse_proxy sure:3000
  }
}
```

### Authentik

In the proxy provider for Sure, add these lines to **Unauthenticated Paths**:

```text
^/api/v1/.*
^/register$
^/oauth/(token|revoke)$
```

### oauth2-proxy

Skip authentication for the same routes:

```sh
--skip-auth-route='^/api/v1/' \
--skip-auth-route='^/register$' \
--skip-auth-route='^/oauth/(token|revoke)$'
```

### Cloudflare Access

Add an Access application for each path below `sure.example.com` (`/api/v1`,
`/register`, `/oauth/token`, `/oauth/revoke`) with a single **Bypass** policy
for everyone. More specific paths take precedence over the application that
covers the whole host.

## Checking it

From a computer without a gateway session, this should answer with Sure's
JSON, not a redirect or a login page:

```sh
curl -i https://sure.example.com/api/v1/auth/sso_providers
```

Then enter the address in the app. If it still names a gateway, the request
is still being sent to the gateway's login page.

## Moved addresses

If the app says the server sends it on to another address, the address you
entered redirects to another one, as from `example.com` to
`www.example.com`. Enter the address it ends up on. The app does not follow
such redirects itself, so that it never sends your details to an address you
did not enter.
