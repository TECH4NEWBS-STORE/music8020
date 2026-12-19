#!/bin/sh
# Builds harbour-music8020 noarch RPM inside the build container (podman image).
set -e
V=0.3.5
N=harbour-music8020
W=/tmp/rpmbuild
mkdir -p $W/SOURCES $W/SPECS
mkdir -p /tmp/$N-$V
cp -r /src/qml /src/python /src/icons /src/$N.desktop /tmp/$N-$V/
find /tmp/$N-$V -name __pycache__ -prune -exec rm -rf {} +
tar -C /tmp -czf $W/SOURCES/$N-$V.tar.gz $N-$V
rpmbuild --define "_topdir $W" -bb /src/rpm/$N.spec
mkdir -p /src/dist
cp $W/RPMS/noarch/$N-$V-*.rpm /src/dist/
