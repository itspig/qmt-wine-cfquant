FROM scottyhardy/docker-wine:stable-11.0-20260531

ARG CFQUANT_VERSION=0.2.102
LABEL org.opencontainers.image.title="qmt-wine-cfquant" \
      org.opencontainers.image.description="Wine runtime image for QMT + CFQuant (QMT data mounted at /work)" \
      org.opencontainers.image.version="${CFQUANT_VERSION}" \
      qmt.cfquant.version="${CFQUANT_VERSION}"

ENV WINEARCH=wow64 \
    WINEPREFIX=/work/wineprefix \
    DISPLAY=:99 \
    LANG=zh_CN.GBK \
    LC_ALL=zh_CN.GBK \
    TZ=Asia/Shanghai \
    LIBGL_ALWAYS_SOFTWARE=1 \
    QT_OPENGL=software \
    QTWEBENGINE_DISABLE_SANDBOX=1 \
    QMT_DATA_DIR=/work \
    QMT_AUTOSTART=1 \
    CFQUANT_AUTOSTART=1 \
    ENABLE_X11VNC=1 \
    CFQUANT_WINE_FIX=1

RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      x11vnc openbox scrot fonts-wqy-microhei iproute2 xauth procps curl ca-certificates python3 \
    && rm -rf /var/lib/apt/lists/*

COPY scripts/ /opt/qmt-wine/scripts/
RUN chmod +x /opt/qmt-wine/scripts/*.sh /opt/qmt-wine/scripts/*.py

USER root
VOLUME ["/work"]
EXPOSE 5900 8765

HEALTHCHECK --interval=30s --timeout=10s --start-period=120s --retries=5 \
  CMD ["/opt/qmt-wine/scripts/healthcheck.sh"]

ENTRYPOINT ["/opt/qmt-wine/scripts/entrypoint.sh"]
