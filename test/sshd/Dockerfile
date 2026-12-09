# A throwaway SSH server for test/sshkeys.hyperxtalkscript (SFTP with key
# files, and SCP).  Started by test/sshd/run.sh; holds nothing but a user
# "tester" whose password and keys are made up for the test.
FROM ubuntu:24.04
RUN apt-get update -qq && apt-get install -y -qq openssh-server > /dev/null && rm -rf /var/lib/apt/lists/* \
 && mkdir -p /run/sshd && useradd -m -s /bin/bash tester && echo 'tester:hxtnet-test' | chpasswd
COPY start.sh /start.sh
EXPOSE 22
CMD ["/bin/bash", "/start.sh"]
