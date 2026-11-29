# Reconstructed Paperless chart

This chart reconstructs the resources last applied by the unavailable
`charts.worli.dev` chart version 0.1.75. It preserves the existing resource
names, PVCs, and service configuration; it is not the original chart
and does not implement all of its options.

The database password is stored as a SealedSecret for the Andromeda cluster
and referenced by both deployments. The encrypted value is bound to the
`paperless-database-credentials` name and `hermans-code-paperless` namespace.
Changing either requires resealing the existing database password.

Paperless 3 uses a separate sealed signing key. Rotating it invalidates existing
sessions and signed tokens. Duplicate documents are rejected and deleted from
the consume directory; archive file generation defaults to always.

Before deploying, back up PostgreSQL and the document volumes, and review the
Argo CD diff carefully. Paperless automated sync is disabled in this repository.
Major upgrades run database migrations; rollback requires restoring a compatible
database and document backup.
