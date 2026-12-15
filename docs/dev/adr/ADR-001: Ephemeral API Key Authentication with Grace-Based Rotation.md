# ADR-001: Ephemeral API Key Authentication with Grace-Based Rotation

## Status
Accepted

## Context

The web service is public and unauthenticated, but requires **rate and abuse protection**. Traditional API key models (long-lived, user-managed) are overly complex for our scenario. We need a **self-managing key system** that can throttle bad clients and encourage proper key rotation, with minimal impact on user experience or operational overhead.

## Decision

We will implement a **server-issued ephemeral API key** system with:
- **Structured, versioned, non-reversible keys**
- **Expiration with a post-expiry grace window**
- **Automatic rotation with new key issued in response headers**
- **Promotion of the new key upon first use**
- **Optional warning headers before expiration threshold**

Key details:
- Keys are generated with a version prefix, encoded timestamp, anonymized client fingerprint (HMAC of IP + salt), and random suffix.
- Redis is used to store key metadata (issued/expiry timestamps, usage count, successor key, etc.).
- Expired keys are permitted a small number of uses (grace), during which the server returns a new key via `X-New-API-Key` response header.
- On first use of the new key, it is promoted to active and the old key is retired.
- `X-API-Key-Expires-In` is optionally sent in responses nearing key expiration.

## Alternatives Considered

- **JWTs**: Rejected due to poor fit for rotation, inability to revoke individually, and lack of usage tracking.
- **Permanent keys with revocation lists**: Rejected due to unnecessary user management and storage concerns for a public service.
- **Basic IP throttling**: Rejected due to lack of entropy and high false positive/negative potential.

## Consequences

- Keys can be issued without user registration, while still controlling abuse.
- Clients are expected to adopt new keys silently, reducing the need for formal key lifecycle management.
- Redis must be available for key state management.
- Future enhancements (e.g., revocation, scoped keys, rate tiers) are possible without changing key format or flow.
