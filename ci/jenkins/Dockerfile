# Jenkins with the Pipeline plugins, the Docker CLI (host Docker through the mounted socket) and Helm.
FROM jenkins/jenkins:2.580.3-lts-jdk21
USER root
RUN curl -fsSL https://download.docker.com/linux/static/stable/x86_64/docker-27.4.1.tgz | tar -xz -C /usr/local/bin --strip-components=1 docker/docker \
 && curl -fsSL https://get.helm.sh/helm-v4.3.2-linux-amd64.tar.gz | tar -xz -C /usr/local/bin --strip-components=1 linux-amd64/helm
USER jenkins
RUN jenkins-plugin-cli --plugins workflow-aggregator pipeline-stage-view
ENV JAVA_OPTS="-Djenkins.install.runSetupWizard=false"
COPY init.groovy.d/ /usr/share/jenkins/ref/init.groovy.d/
