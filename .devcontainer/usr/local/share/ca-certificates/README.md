---
title: Build-time certificate authorities
subtitle: Where a build behind a re-signing proxy places its certificate
description: Explains the directory that the development container build mounts to trust a proxy certificate.
owner: Adam Moss
diataxis_type: how-to
icon: lucide/key-round
---

# Build-time certificate authorities

The development container's image is built with this directory mounted, and
any certificate in it with a `.crt` suffix is added to the image's trust
store before anything is downloaded. Put the certificate of a proxy that
re-signs TLS here, in PEM form, when the image is built behind one.

The repository holds no certificate: a `.crt` file here is ignored by git, so
a certificate one network needs is never committed for every contributor to
trust. At run time, the tools that mise installs take the same certificate from
`MISE_EXTRA_CA_CERTS`.
