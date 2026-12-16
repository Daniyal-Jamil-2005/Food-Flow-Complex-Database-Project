# Recovery objectives and result

- **RPO objective:** zero records at the selected committed recovery target; a later probe must be excluded.
- **RTO objective:** restore service within 60 seconds in the local Docker environment.
- **Measured result:** the pre-target row was present and post-target row absent. Restore startup took 6 seconds, meeting the local RTO.
- **Production limitation:** all containers share one host. These are not off-site disaster-recovery guarantees, and WAL retention/restore testing must be repeated on separate infrastructure.
