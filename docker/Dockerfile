FROM golang:1.25 AS mftool-builder
RUN CGO_ENABLED=0 go install github.com/kcwu/mftool/cmd/mftool@634561e6821cb8f86c5106e220ce8b4839f9b983

# tilemaker 3.2.0 from source: Ubuntu packages 3.1.0, which writes simplified
# polygons with their rings wound the wrong way round. The patch is tilemaker's
# own commit 789e5a15 (systemed/tilemaker#933), merged after 3.2.0: without it, a
# polygon whose first two points round to the same tile coordinate can be dropped
# from the tile. Remove the patch once a release carries it.
FROM ubuntu:26.04 AS tilemaker-builder
ENV DEBIAN_FRONTEND=noninteractive
ARG TILEMAKER_VERSION=3.2.0
ARG TILEMAKER_SHA256=7f8a49412e6e0fbe8d9230ccf8ec8a9be442c9d765d4bd6a63465ca82c087f75
RUN sed -i 's,archive.ubuntu.com,free.nchc.org.tw,g' /etc/apt/sources.list.d/ubuntu.sources \
    && apt-get update && apt-get install -y --no-install-recommends \
        build-essential ca-certificates cmake curl patch \
        libboost-filesystem-dev libboost-program-options-dev \
        liblua5.1-0-dev libshp-dev libsqlite3-dev rapidjson-dev zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*
COPY tilemaker-ring-collapse.patch /tmp/
RUN set -e; cd /tmp; \
    curl -fsSL -o tilemaker.tar.gz \
        "https://github.com/systemed/tilemaker/archive/refs/tags/v${TILEMAKER_VERSION}.tar.gz"; \
    echo "${TILEMAKER_SHA256}  tilemaker.tar.gz" | sha256sum -c -; \
    tar xzf tilemaker.tar.gz; cd "tilemaker-${TILEMAKER_VERSION}"; \
    patch -p1 < /tmp/tilemaker-ring-collapse.patch; \
    cmake -S . -B build -DCMAKE_BUILD_TYPE=Release; \
    cmake --build build -j"$(nproc)" --target tilemaker; \
    cp build/tilemaker /usr/local/bin/tilemaker

FROM ubuntu:26.04

# Prevent interactive prompts during package installation
ENV DEBIAN_FRONTEND=noninteractive

# Set locale to UTF-8
ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8

# Since 24.04 apt sources live in deb822 format; /etc/apt/sources.list is empty.
RUN sed -i 's,archive.ubuntu.com,free.nchc.org.tw,g' /etc/apt/sources.list.d/ubuntu.sources
RUN apt-get update

ENV TZ=Asia/Taipei
RUN echo $TZ > /etc/timezone && apt-get install -y --no-install-recommends tzdata
RUN ln -snf /usr/share/zoneinfo/$TZ /etc/localtime && dpkg-reconfigure -f noninteractive tzdata

# i386 libs: tools/jmc-0.8/linux/jmc_cli is a 32-bit binary.
RUN dpkg --add-architecture i386 && \
    apt-get update && apt-get upgrade -y && \
    apt-get install -y --no-install-recommends \
        7zip \
        aria2 \
        bash \
        curl \
        default-jre-headless \
        gdal-bin \
        git \
        libc6:i386 libncurses6:i386 libstdc++6:i386 \
        librsvg2-bin \
        libsqlite3-mod-spatialite \
        locales \
        make \
        nsis \
        osmctools \
        osmium-tool \
        python3-gdal \
        python3-pip \
        python3-rasterio \
        python3-requests \
        python3-tqdm \
        python3-unidecode \
        pyosmium \
        sudo \
        tilemaker \
        tree \
        unzip \
        zip \
        zstd \
    && rm -rf /var/lib/apt/lists/*

# Python packages: apt owns the compiled stack (numpy, GDAL, rasterio, osmium),
# pip only adds the pinned pure-Python packages in requirements.txt.
# pip cannot uninstall apt packages ("installed by debian"), and the apt
# bindings are built against Debian's numpy ABI, so pip must never replace
# them. Pin every apt-owned distribution as a constraint (except the packaging
# tools) so a pip dependency asking for another numpy/rasterio/... fails with a
# clear resolver error or picks an older compatible release.
RUN python3 -c 'import importlib.metadata as m; \
        [print(f"{d.name}=={d.version}") for d in m.distributions() \
         if str(d.locate_file("")).startswith("/usr/lib/python3/dist-packages") \
         and d.name.lower() not in ("pip", "setuptools", "wheel")]' \
        | sort -f > /etc/pip-constraints.txt
COPY requirements.txt /tmp/requirements.txt
RUN pip3 install --no-cache-dir --break-system-packages \
        -c /etc/pip-constraints.txt -r /tmp/requirements.txt \
    && rm /tmp/requirements.txt
# Guard ad-hoc `pip install` inside the container too.
ENV PIP_CONSTRAINT=/etc/pip-constraints.txt

ARG USER_ID=1000
ARG GROUP_ID=1000

# default-java follows default-jre (OpenJDK 25 on 26.04).
ENV JAVA_HOME=/usr/lib/jvm/default-java

RUN locale-gen en_US.UTF-8
ENV LANG=en_US.UTF-8
ENV LC_ALL=en_US.UTF-8
RUN set -e && \
    # Create or modify group
    if getent group ${GROUP_ID} >/dev/null; then \
        GROUP_NAME=$(getent group ${GROUP_ID} | cut -d: -f1); \
    else \
        groupadd -g ${GROUP_ID} builder; \
        GROUP_NAME=builder; \
    fi && \
    # Create user with the group
    if id -u ${USER_ID} >/dev/null 2>&1; then \
        USER_NAME=$(id -un ${USER_ID}); \
        usermod -l builder -d /home/builder -m ${USER_NAME} 2>/dev/null || true; \
    else \
        useradd -m -s /bin/bash -u ${USER_ID} -g ${GROUP_ID} builder; \
    fi && \
    # Set password and sudo permissions
    echo "builder:builder" | chpasswd && \
    usermod -aG sudo builder && \
    echo "builder ALL=(ALL) NOPASSWD:ALL" >> /etc/sudoers

RUN mkdir -p /home/builder/bin
COPY --from=mftool-builder /go/bin/mftool /usr/local/bin/mftool
# Ahead of the packaged tilemaker on PATH; that package stays installed for the
# shared libraries this build loads.
COPY --from=tilemaker-builder /usr/local/bin/tilemaker /usr/local/bin/tilemaker
RUN tilemaker --help > /dev/null
COPY --chown=builder:builder build.sh /home/builder/bin/build.sh
RUN chmod +x /home/builder/bin/build.sh

USER builder
WORKDIR /workspace
SHELL ["/bin/bash", "-c"]
CMD ["/bin/bash"]
