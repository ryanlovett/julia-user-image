FROM buildpack-deps:jammy-scm

ENV LC_ALL=en_US.UTF-8
ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US.UTF-8
ENV DEBIAN_FRONTEND=noninteractive
ENV NB_USER=jovyan
ENV NB_UID=1000
ENV SHELL=/bin/bash

ENV CONDA_DIR=/srv/conda
ENV JULIA_DIR=/srv/julia

ENV PATH=${JULIA_DIR}/bin:${CONDA_DIR}/bin:$PATH

ENV TZ=America/Los_Angeles
RUN ln -snf /usr/share/zoneinfo/$TZ /etc/localtime && echo $TZ > /etc/timezone

RUN adduser --disabled-password --gecos "Default Jupyter user" ${NB_USER}

# Useful utils that folks sort of take for granted
RUN apt-get update -qq --yes && \
    apt-get install --yes -qq \
        less \
        htop \
        man \
        nano \
        screen \
        tar \
        tmux \
        wget \
        vim \
        zip \
        tini \
        build-essential \
        locales \
        dbus-x11 \
        xorg \
        xubuntu-icon-theme \
        xfce4 \
        > /dev/null

RUN echo "${LC_ALL} UTF-8" > /etc/locale.gen && \
    locale-gen

# Install all apt packages
COPY apt.txt /tmp/apt.txt
RUN apt-get -qq update --yes && \
    apt-get -qq install --yes --no-install-recommends \
        $(grep -v ^# /tmp/apt.txt) && \
    apt-get -qq purge && \
    apt-get -qq clean && \
    rm -rf /var/lib/apt/lists/*

RUN mkdir -p ${JULIA_DIR} && chown ${NB_USER}:${NB_USER} ${JULIA_DIR}

WORKDIR /home/jovyan

COPY install-miniforge.bash /tmp/install-miniforge.bash
RUN /tmp/install-miniforge.bash

USER ${NB_USER}

COPY environment.yml /tmp/environment.yml
RUN mamba env update -q -p ${CONDA_DIR}  -f /tmp/environment.yml && mamba clean -afy

USER root
ENV PLAYWRIGHT_BROWSERS_PATH=${CONDA_DIR}
RUN playwright install-deps
RUN chown -Rh jovyan:jovyan /srv/conda

USER ${NB_USER}

# DH-330, similar to DH-164
ENV PLAYWRIGHT_BROWSERS_PATH=${CONDA_DIR}
RUN playwright install chromium

# 2024-01-13 sknapp: incompatible due to notebook 7
# RUN jupyter contrib nbextensions install --sys-prefix --symlink && \
#     jupyter nbextensions_configurator enable --sys-prefix

COPY install-julia.bash /tmp/install-julia.bash
RUN /tmp/install-julia.bash

ENV JULIA_DEPOT_PATH=${JULIA_DIR}/pkg
ENV JULIA_CPU_TARGET=x86-64-v3

RUN JUPYTER_DATA_DIR=${CONDA_DIR}/share/jupyter julia -e 'using Pkg; Pkg.add("IJulia"); using IJulia; installkernel("Julia");'

COPY install-julia-packages.jl /tmp/install-julia-packages.jl
RUN /tmp/install-julia-packages.jl
RUN julia -e 'println(Sys.CPU_NAME)'

ENTRYPOINT ["tini", "--"]
