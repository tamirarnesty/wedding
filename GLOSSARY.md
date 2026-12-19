# Wedding Invitation

The bilingual invitation site for Emily and Tamir and the guest response flow around it.

## Language

**Draft**:
Unfinished RSVP text held only in the guest's browser storage, saved automatically as it is typed and discarded when the dummy preview form is submitted. A Draft is never sent to a server.
_Avoid_: RSVP response, submission

**Session**:
The HMAC-signed `__Host-session` cookie that proves a guest entered the shared site password. It carries issue and expiry time, no user id. `SESSION_SECRET` rotation revokes every Session.
_Avoid_: account, user session

**LoginCounter**:
The Durable Object class that counts failed password attempts for one visitor and locks that visitor after too many failures in a window. One class, one instance per visitor id.
_Avoid_: rate limiter, captcha
