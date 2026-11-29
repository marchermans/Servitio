# Reconstructed Paperless chart

This chart reconstructs the resources last applied by the unavailable
`charts.worli.dev` chart version 0.1.75. It preserves the existing resource
names, images, PVCs, and service configuration; it is not the original chart
and does not implement all of its options.

The database password is stored as a SealedSecret for the Andromeda cluster
and referenced by both deployments. The encrypted value is bound to the
`paperless-database-credentials` name and `hermans-code-paperless` namespace.
Changing either requires resealing the existing database password.

Before deploying, back up PostgreSQL and the document volumes, and review the
Argo CD diff carefully. Paperless automated sync is disabled in this repository.
Moving the password to a Secret changes both pod templates and restarts those
workloads. The live parent Application is paused separately; do not resume it
until its source contains the intended Paperless sync policy.
