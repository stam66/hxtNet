#!/bin/bash
# Starts the test SSH server in Docker on port 2222 and makes the keys the
# test logs in with (build/test/sshkeys).  Needs Docker and ssh-keygen.
#   test/sshd/run.sh         start (builds the image the first time)
#   test/sshd/run.sh stop    stop and remove it
cd "$(dirname "$0")/../.."
docker rm -f hxtnet-sshd > /dev/null 2>&1
[ "$1" = stop ] && exit 0
K=build/test/sshkeys
if [ ! -f $K/ed25519 ]; then
  mkdir -p $K
  ssh-keygen -q -t ed25519 -N '' -C hxtnet-test -f $K/ed25519
  ssh-keygen -q -t ed25519 -N 'key words' -C hxtnet-test -f $K/ed25519-locked
  ssh-keygen -q -t rsa -b 3072 -N '' -C hxtnet-test -f $K/rsa
  ssh-keygen -q -t rsa -b 3072 -m PEM -N 'key words' -C hxtnet-test -f $K/rsa-pem-locked
  ssh-keygen -q -t ecdsa -N '' -C hxtnet-test -f $K/ecdsa
  # a key the server has not been given
  mkdir -p $K/other
  ssh-keygen -q -t ed25519 -N '' -C hxtnet-test -f $K/other/stranger
fi
docker build -q -t hxtnet-sshd test/sshd > /dev/null || exit 1
docker run -d --name hxtnet-sshd -p 2222:22 -v "$PWD/$K":/keys:ro hxtnet-sshd > /dev/null || exit 1
echo "SSH test server on port 2222"
