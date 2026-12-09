#!/bin/bash
# Inside the container: take the public keys given in /keys, then serve.
mkdir -p /home/tester/.ssh /home/tester/files
cat /keys/*.pub > /home/tester/.ssh/authorized_keys 2> /dev/null
printf 'ssh file contents' > /home/tester/files/hello.txt
chown -R tester:tester /home/tester
chmod 700 /home/tester/.ssh; chmod 600 /home/tester/.ssh/authorized_keys
exec /usr/sbin/sshd -D -e
