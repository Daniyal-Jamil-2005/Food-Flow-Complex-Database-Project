CREATE EXTENSION IF NOT EXISTS citus;

SELECT citus_set_coordinator_host('coord-hq', 5432);
SELECT citus_add_node('w-lhr', 5432)
WHERE NOT EXISTS (SELECT 1 FROM pg_dist_node WHERE nodename = 'w-lhr' AND nodeport = 5432);
SELECT citus_add_node('w-khi', 5432)
WHERE NOT EXISTS (SELECT 1 FROM pg_dist_node WHERE nodename = 'w-khi' AND nodeport = 5432);
SELECT citus_add_node('w-isb', 5432)
WHERE NOT EXISTS (SELECT 1 FROM pg_dist_node WHERE nodename = 'w-isb' AND nodeport = 5432);
