# Part 6.2 — Modern deployment comparison

| Option | Scalability and availability | Cost behaviour | Operational effort | FoodFlow decision |
|---|---|---|---|---|
| On-premises | Hardware and independent sites must be bought before scaling; power and site failures are ours | Capital expenditure plus staff, power and spare hardware | Highest | Best for strict residency, but excessive for this academic peak |
| Cloud-hosted VMs | Vertical resize and additional workers are straightforward; failure domains and regions are selectable | Hourly/monthly compute, storage, backup and network costs | High: we patch and replicate PostgreSQL/Citus/MongoDB ourselves | **Recommended for this project because it preserves the demonstrated architecture** |
| Database-as-a-service | Automated backups, patching and failover are attractive | Highest recurring premium per node; Citus topology may not be available | Lowest | Choose managed PostgreSQL/MongoDB only if Citus-specific features are not required |
| Distributed SQL service | Consensus replication and elastic scale suit global workloads | More nodes and egress can increase price; application migration has a cost | Lower than self-managed distributed databases | Strong future alternative, especially YugabyteDB when availability is weighted above PostgreSQL compatibility |

## Baseline cloud estimate

The measured local deployment fits each database container below 768 MiB, but production sizing uses larger 4 GiB/2-vCPU VMs for headroom and independent failure domains. The production model has eight nodes: Citus coordinator, three workers, Lahore standby, three MongoDB members and one API node. The experimental `pg-core` container is excluded because it is not a production copy.

Verified provider inputs from the official pages linked below:

- Basic 4 GiB, 2-vCPU Droplet: **USD 24/month**, including 80 GiB SSD and 4,000 GiB outbound transfer.
- Weekly Droplet backups: **20% of Droplet price**.
- Additional block storage is not required at the current dataset size; it would cost **USD 10 per 100 GiB/month** if needed.

| Component | Quantity | Unit monthly cost | Monthly total |
|---|---:|---:|---:|
| Citus coordinator | 1 | $24 | $24 |
| Citus city workers | 3 | $24 | $72 |
| Lahore standby | 1 | $24 | $24 |
| MongoDB members | 3 | $24 | $72 |
| API node | 1 | $24 | $24 |
| Weekly backups for seven database nodes | 7 | $4.80 | $33.60 |
| Included SSD and outbound transfer | 8 | $0 | $0 |
| **Baseline total B** | | | **$225.60** |

The price is a sizing estimate, not a claim that local Docker timings equal cloud performance. Production nodes must be rerun against the same workload. Extra storage, inter-region egress and managed support are excluded explicitly; inbound transfer is included by the provider.

## Required 30% budget cut

The revised budget must be at most `0.70 × $225.60 = $157.92`.

| Component | Revised choice | Monthly total |
|---|---|---:|
| Coordinator and Lahore primary | Keep two 4 GiB nodes at $24 | $48 |
| Karachi, Islamabad, Lahore standby, three MongoDB members and API | Six 2 GiB/1-vCPU nodes at $12 | $72 |
| Weekly backups for two 4 GiB database nodes | 2 × $4.80 | $9.60 |
| Weekly backups for five 2 GiB database nodes | 5 × $2.40 | $12 |
| Included 50/80 GiB SSD and transfer | Included | $0 |
| **Revised total** | | **$141.60** |
| **Saving** | **37.20%** | **$84.00/month** |

The revised cost is below the $157.92 ceiling. The accepted risk is lower CPU headroom and fewer IOPS on Karachi, Islamabad, MongoDB and the API. Lahore and the coordinator retain larger nodes because they carry the hot voucher path and routing work. The Lahore standby is retained rather than sacrificing the demonstrated failover capability. Load tests must be rerun on the smaller nodes before adopting this option.

## Sources

- [DigitalOcean Droplet pricing](https://www.digitalocean.com/pricing/droplets)
- [DigitalOcean Volumes pricing](https://www.digitalocean.com/pricing/volumes)
