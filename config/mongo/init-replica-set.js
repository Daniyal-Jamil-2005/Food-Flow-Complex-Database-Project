try {
  const status = rs.status();
  if (status.ok) {
    print(`Replica set already initialized: ${status.set}`);
  }
} catch (error) {
  print("Initializing replica set rs0");
  try {
    rs.initiate({
      _id: "rs0",
      members: [
        { _id: 0, host: "mongo-lhr:27017", tags: { city: "lhr" } },
        { _id: 1, host: "mongo-khi:27018", tags: { city: "khi" } },
        { _id: 2, host: "mongo-isb:27019", tags: { city: "isb" } }
      ]
    });
  } catch (initError) {
    print(`Initialization is still in progress: ${initError}`);
  }
}
