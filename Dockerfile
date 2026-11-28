# ---- builder: download + assemble tomcat layout ----
FROM rockylinux:10-minimal AS builder

LABEL maintainer="greg@senia.org"

ENV TOMCAT_VERSION=9.0.112 \
    CATALINA_HOME=/opt/tomcat

RUN microdnf -y install \
      ca-certificates \
      curl \
      unzip \
      tar && \
    mkdir -p ${CATALINA_HOME} && \
    curl -fsSL "https://dlcdn.apache.org/tomcat/tomcat-9/v${TOMCAT_VERSION}/bin/apache-tomcat-${TOMCAT_VERSION}.tar.gz" \
      | tar -xz --strip-components=1 -C ${CATALINA_HOME} && \
    # trim tomcat junk
    rm -rf \
      ${CATALINA_HOME}/webapps/docs \
      ${CATALINA_HOME}/webapps/examples \
      ${CATALINA_HOME}/webapps/manager \
      ${CATALINA_HOME}/webapps/host-manager \
      ${CATALINA_HOME}/webapps/ROOT \
      ${CATALINA_HOME}/bin/*.bat \
      ${CATALINA_HOME}/bin/*.tar.gz \
      ${CATALINA_HOME}/bin/*.exe \
      ${CATALINA_HOME}/bin/*.dll \
      ${CATALINA_HOME}/bin/*.bat && \
    microdnf -y clean all && rm -rf /var/cache/yum

# postgres driver
RUN curl -fsSL -o ${CATALINA_HOME}/lib/postgresql.jar \
  https://repo1.maven.org/maven2/org/postgresql/postgresql/42.7.8/postgresql-42.7.8.jar

# KEEP WAR COMPRESSED (do NOT unzip)
WORKDIR ${CATALINA_HOME}/webapps
RUN curl -fsSL -o xwiki.war \
  https://nexus.xwiki.org/nexus/content/groups/public/org/xwiki/platform/xwiki-platform-distribution-war/16.10.15/xwiki-platform-distribution-war-16.10.15.war && \
  mkdir -p xwiki && cd xwiki && unzip -x ../xwiki.war && rm ../xwiki.war


# ---- runtime: only what we need to run ----
FROM rockylinux:10-minimal

LABEL maintainer="greg@senia.org"

ENV CATALINA_HOME=/opt/tomcat

# Java only in runtime image (no curl/tar)
RUN microdnf -y update && \
    microdnf -y --setopt=install_weak_deps=0 --setopt=tsflags=nodocs install \
      java-21-openjdk-headless \
      fontconfig \
      dejavu-sans-fonts && \
      ca-certificates && \
    microdnf -y clean all && rm -rf /var/cache/yum && \
    rm -rf /usr/share/doc /usr/share/man /usr/share/info /usr/share/locale || true && \
    rm -f /usr/lib/jvm/java-21-openjdk-*/lib/src.zip || true

# Copy the prepared Tomcat tree (includes xwiki.war + postgres jar)
COPY --from=builder ${CATALINA_HOME} ${CATALINA_HOME}

# your env (no sed required if you use setenv.sh)
WORKDIR /opt/tomcat/bin
COPY java_env /opt/tomcat/bin/java_env
RUN printf '%s\n' '#!/bin/sh' '. /opt/tomcat/bin/java_env' > /opt/tomcat/bin/setenv.sh && \
    chmod 755 /opt/tomcat/bin/setenv.sh

EXPOSE 8080
CMD ["/opt/tomcat/bin/catalina.sh", "run"]
