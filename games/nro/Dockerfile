FROM eclipse-temurin:8-jdk-jammy AS compiler
COPY Pool.java /tmp/Pool.java
RUN mkdir /classes && javac -d /classes /tmp/Pool.java
FROM eclipse-temurin:8-jre-jammy
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    bash ca-certificates curl unzip xvfb x11-utils x11vnc novnc websockify \
    openbox fonts-dejavu-core nginx-light apache2-utils tini \
    && rm -rf /var/lib/apt/lists/*
COPY --from=compiler /classes/ /opt/cloudcode/
RUN mkdir /opt/microemu && curl -fsSL --retry 3 https://repo.maven.apache.org/maven2/org/microemu/microemulator/2.0.4/microemulator-2.0.4.jar -o /opt/microemu/microemulator.jar && echo "dbd5f3eb8365d3e839d6a203149e0e3776fc1a0585e16ac1fc23f76c9fcae1c6  /opt/microemu/microemulator.jar" | sha256sum -c - && cd /tmp && java -cp /opt/cloudcode Pool /opt/microemu/microemulator.jar --test 8 && rm -rf /tmp/slots
RUN mkdir -p /tmp/.X11-unix && chmod 1777 /tmp/.X11-unix \
    && useradd -m -d /home/container -s /bin/bash container
COPY --chmod=755 start.sh /opt/cloudcode/start.sh
USER container
ENV USER=container HOME=/home/container
WORKDIR /home/container
STOPSIGNAL SIGTERM
ENTRYPOINT ["/usr/bin/tini", "-g", "--"]
CMD ["/opt/cloudcode/start.sh"]
COPY --chmod=644 slots.sh /opt/cloudcode/slots.sh
