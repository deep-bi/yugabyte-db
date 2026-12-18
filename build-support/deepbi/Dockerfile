FROM almalinux:9 AS build

ARG BUILD_UID=1001
ARG BUILD_GID=1001
RUN dnf install -y epel-release dnf-plugins-core && \
    dnf config-manager --set-enabled crb && \
    dnf install -y \
      git gcc gcc-c++ make binutils bison flex perl gettext \
      pkgconf-pkg-config patch diffutils findutils file which hostname procps-ng \
      python3.11 python3.11-pip pam-devel openssl-devel libatomic \
      glibc-langpack-en glibc-langpack-fr glibc-langpack-zh \
      rsync patchelf ninja-build golang curl-minimal ca-certificates tar gzip xz pigz \
      java-11-openjdk-devel maven time util-linux lsof iproute chrony && \
    dnf clean all
RUN ln -s /usr/bin/python3.11 /usr/local/bin/python3 && \
    python3.11 -m pip install --no-cache-dir cmake==3.31.6 && \
    groupadd --gid "$BUILD_GID" ybci && \
    useradd --uid "$BUILD_UID" --gid "$BUILD_GID" --create-home ybci && \
    install -d -m 0750 -o ybci -g ybci /run/chrony && \
    mkdir -p /opt/yb-build /home/ybci/.m2 && \
    chown ybci:ybci /opt/yb-build /home/ybci/.m2
# let CMake find shared librt before the empty glibc archive that full LTO rejects
RUN test -e /usr/lib64/librt.so || ln -s librt.so.1 /usr/lib64/librt.so

ENV LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 \
    JAVA_HOME=/usr/lib/jvm/java-11-openjdk \
    PATH=/home/ybci/.cargo/bin:/usr/local/bin:/usr/bin:/usr/sbin:/bin
USER ybci
RUN curl -fsSL https://sh.rustup.rs -o /tmp/rustup.sh && \
    sh /tmp/rustup.sh -y --profile minimal && rm /tmp/rustup.sh
COPY build.sh prepare-tests.sh test-prebuilt.sh check_maven.sh check_reports.py maven-settings.xml \
     select_cpp_tests.py el9-lto-archive.sh /ci/
WORKDIR /src

FROM build AS cpp
USER root
RUN dnf install -y --disablerepo='epel*' gdb strace libcap perl-Module-Build && \
    dnf clean all && \
    setcap cap_sys_ptrace=ep "$(readlink -f /usr/bin/gdb)" && \
    setcap cap_sys_ptrace=ep "$(readlink -f /usr/bin/strace)"
# pg_partman runs pg_prove against ysqlsh
RUN cd /tmp && \
    curl -fsSL --retry 3 -o pgtap.tar.gz \
      https://cpan.metacpan.org/authors/id/D/DW/DWHEELER/TAP-Parser-SourceHandler-pgTAP-3.37.tar.gz && \
    echo '6e928581442a1e687131f7b5d6f4ff44b7f8dcdf798d2d076bdcd07d8b7a597d  pgtap.tar.gz' | sha256sum -c - && \
    tar -xzf pgtap.tar.gz && cd TAP-Parser-SourceHandler-pgTAP-3.37 && \
    perl Build.PL --installdirs vendor && ./Build install && pg_prove --version && \
    cd /tmp && rm -rf TAP-Parser-SourceHandler-pgTAP-3.37 pgtap.tar.gz
COPY cpp-entrypoint.sh /ci/
ENTRYPOINT ["bash", "/ci/cpp-entrypoint.sh"]

FROM rockylinux:9 AS smoke

ARG BUILD_UID=1001
ARG BUILD_GID=1001
RUN dnf install -y \
      pam openssl-libs libatomic libxcrypt-compat glibc-langpack-en \
      python3 procps-ng findutils tar gzip shadow-utils util-linux time && \
    dnf clean all && \
    groupadd --gid "$BUILD_GID" ybci && \
    useradd --uid "$BUILD_UID" --gid "$BUILD_GID" --create-home ybci && \
    echo 'ybci:yb-ci-smoke-password' | chpasswd && \
    printf '%s\n' 'auth required pam_unix.so' 'account required pam_unix.so' \
      > /etc/pam.d/yb-ci
ENV LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
COPY smoke.sh /ci/
USER ybci
WORKDIR /home/ybci
