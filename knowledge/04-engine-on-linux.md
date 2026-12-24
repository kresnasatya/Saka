# Compile Engine on Linux

I make code refactoring in Saka since I have plan to make Saka available on other platform like Linux and Windows.

The first starting point is Linux. I can test it by create Linux machine in OrbStack.


1. Start a Linux machine that can read the repository but not change it:

```bash
docker run -d --name saka-linux -v "$PWD":/host:ro swift:6.2-noble sleep infinity
```

2. Copy the sources in and build the engine. Repeat this step after every change:

```bash
docker exec saka-linux bash -c '
    mkdir -p /work && cd /work
    rm -rf Package.swift Sources Tests
    cp -r /host/Package.swift /host/Sources /host/Tests .
    swift build --target Engine
'
```

It ends with `Build of target: 'Engine' complete!`. Later builds are quicker, because `/work/.build` stays in the container. The `.build` folder on the Mac is never touched.

3. Look around inside, if needed:

```bash
docker exec -it w /work saka-linux bash
```

4. Stop it, and start it again another today:

```bash
docker stop -t saka-linux
docker start saka-linux
```

`docker rm -f saka-linux` removes it for good. `docker rmi swift:6.2-noble` frees the disk space.

Keep `--target Engine`. A plain `swift build` also tries `Platform` and `Saka`, which are macOS code and fail on Linux.

This compiles the engine; it does not open a page. `swift test` does not work there yet either: the tests need a platform. The test run below used a temporary backend and package that were never added to the repository.
