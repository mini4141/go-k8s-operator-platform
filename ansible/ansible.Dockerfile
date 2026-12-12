# Ansible in a container (nothing installed on the PC). It reaches the kind node through the Docker socket.
FROM python:3.13-slim
RUN pip install --no-cache-dir ansible-core==2.22.1 \
 && ansible-galaxy collection install community.docker:==5.4.2 \
 && python - <<'PY'
import urllib.request, tarfile, io
data = urllib.request.urlopen("https://download.docker.com/linux/static/stable/x86_64/docker-27.4.1.tgz").read()
with tarfile.open(fileobj=io.BytesIO(data)) as t:
    m = t.getmember("docker/docker"); m.name = "docker"; t.extract(m, "/usr/local/bin")
PY
WORKDIR /ansible
ENV ANSIBLE_HOST_KEY_CHECKING=False ANSIBLE_STDOUT_CALLBACK=default ANSIBLE_FORCE_COLOR=0
ENTRYPOINT ["ansible-playbook"]
