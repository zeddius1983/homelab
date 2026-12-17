# Plasm (pl.asm) — Phase-Locked ASM /dev/kfd AI inference engine for AMD silicon.
#
# Both build args come from the setup wizard:
#   wizard/00-gpu.runtime      -> PLASM_GPU      (gfx1151 | gfx1201)
#   wizard/01-context.runtime  -> PLASM_MAX_SEQ  (16384 | 65536 | 262144 | 1048576; gfx1151 only)
#
# The build stage uses ROCm 10.0 (AMD LLVM 23.0.0git in /opt/rocm/llvm/bin),
# matching what upstream tests arch/gfx1151/ against. Because the resulting
# qwen4_kfd engine is a static zero-libc ELF binary talking directly to /dev/kfd,
# the runtime stage is a minimal Ubuntu 24.04 image (plus Python 3 stdlib for
# plasm_openai.py) with no ROCm userspace needed.

ARG ROCM_BUILD_IMAGE=docker.io/rocm/dev-ubuntu-24.04:10.0.0-full

### Build stage — assemble & verify AMDGPU kernels and static /dev/kfd engines
FROM ${ROCM_BUILD_IMAGE} AS build

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       binutils gcc make xz-utils git curl ca-certificates python3 python3-numpy \
    && rm -rf /var/lib/apt/lists/*

# Upstream requires NASM >= 3.0 (-w-reloc-rel / -w-reloc-abs); Ubuntu 24.04 ships 2.16.
ARG NASM_VERSION=3.02
RUN curl -fsSL "https://www.nasm.us/pub/nasm/releasebuilds/${NASM_VERSION}/nasm-${NASM_VERSION}.tar.xz" \
       -o /tmp/nasm.tar.xz \
    && tar -xf /tmp/nasm.tar.xz -C /tmp \
    && cd "/tmp/nasm-${NASM_VERSION}" \
    && ./configure --prefix=/usr/local \
    && make -j"$(nproc)" nasm \
    && install -m 0755 nasm /usr/local/bin/nasm \
    && rm -rf /tmp/nasm.tar.xz "/tmp/nasm-${NASM_VERSION}"

# CACHE_BUST is passed fresh by homelab.sh on every build so main is re-cloned
# while the apt layer above stays cached.
ARG CACHE_BUST=0
RUN echo "==> Cloning ROCm/plasm (cache-bust: ${CACHE_BUST})" \
    && git clone --depth 1 https://github.com/ROCm/plasm.git /src

# Pre-tokenizer Unicode tables required by arch/gfx1151/tools/serve/plasm_openai.py.
RUN mkdir -p /stage/share \
    && curl -fsSL https://raw.githubusercontent.com/ggml-org/llama.cpp/master/src/unicode-data.cpp \
       -o /stage/share/unicode-data.cpp

WORKDIR /src

ARG PLASM_GPU=gfx1151
ARG PLASM_MAX_SEQ=65536

RUN set -eu; \
    mkdir -p /stage/bin; \
    echo "==> Building Plasm for ${PLASM_GPU} (PLASM_MAX_SEQ=${PLASM_MAX_SEQ})"; \
    case "${PLASM_GPU}" in \
        gfx1151) \
            export LLVM=/opt/rocm/llvm/bin; \
            export PATH="${PATH}:${LLVM}"; \
            bash arch/gfx1151/translate/build_kernels.sh \
                -o /src/arch/gfx1151/build/isa \
                arch/gfx1151/translate/lists/qwen4_mtp3.txt \
                arch/gfx1151/translate/lists/qwen4_other.txt; \
            bash arch/gfx1151/engines/qwen4ctx/build_qsa.sh; \
            bash arch/gfx1151/engines/qwen4ctx/build_prefill.sh; \
            bash arch/gfx1151/engines/qwen4ctx/pf_gemm/build_pf.sh; \
            PF=1 PF_C=512 MAX_SEQ="${PLASM_MAX_SEQ}" bash arch/gfx1151/tools/build_qwen4.sh; \
            cp arch/gfx1151/build/engine/qwen4/build/qwen4_kfd /stage/bin/qwen4_kfd; \
            SERVE=1 PF=1 PF_C=512 MAX_SEQ="${PLASM_MAX_SEQ}" bash arch/gfx1151/tools/build_qwen4.sh; \
            cp arch/gfx1151/build/engine/qwen4/build/qwen4_kfd /stage/bin/qwen4_kfd_serve; \
            mkdir -p /stage/arch/gfx1151/tools/serve /stage/arch/gfx1201/tests/tok; \
            cp arch/gfx1151/tools/serve/plasm_openai.py /stage/arch/gfx1151/tools/serve/; \
            cp -r arch/gfx1201/tests/tok/. /stage/arch/gfx1201/tests/tok/ ;; \
        gfx1201) \
            make -C arch/gfx1201/engines/qwen4 -j"$(nproc)" all verify; \
            cp arch/gfx1201/engines/qwen4/build/qwen4_kfd /stage/bin/qwen4_kfd ;; \
        *) \
            echo "Unknown PLASM_GPU '${PLASM_GPU}' (want gfx1151 or gfx1201)" >&2; exit 1 ;; \
    esac

### Runtime stage — minimal Ubuntu 24.04 (static zero-libc engine + Python stdlib)
FROM docker.io/library/ubuntu:24.04

# distrobox-init's first-start packages, preinstalled from the shared list so a
# fresh box doesn't download them (lib/distrobox-deps; context passed by homelab).
COPY --from=distrobox-deps . /tmp/distrobox-deps/
RUN sh /tmp/distrobox-deps/apt.sh && rm -rf /tmp/distrobox-deps

RUN apt-get update \
    && apt-get install -y --no-install-recommends python3 ca-certificates \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

ARG PLASM_GPU=gfx1151
ARG PLASM_MAX_SEQ=65536

COPY --from=build /stage/ /opt/plasm/
RUN chmod -R a+rX /opt/plasm \
    && echo "${PLASM_GPU}" > /etc/plasm-gpu \
    && echo "${PLASM_MAX_SEQ}" > /etc/plasm-max-seq

# Exported wrappers — command -pv requires them to live in /usr/bin/
COPY --chmod=0755 plasm_serve.py /opt/plasm/bin/plasm_serve.py
COPY --chmod=0755 plasm.sh /usr/bin/plasm
COPY --chmod=0755 plasm-server.sh /usr/bin/plasm-server

CMD ["/bin/bash"]
