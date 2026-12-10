FROM alpine:3.20
RUN apk add --no-cache curl bash ca-certificates tor openvpn unzip iproute2 \
 && curl -fsSL -o /tmp/wp.tgz https://github.com/pufferffish/wireproxy/releases/download/v1.0.9/wireproxy_linux_amd64.tar.gz \
 && tar -xzf /tmp/wp.tgz -C /usr/local/bin wireproxy \
 && curl -fsSL -o /tmp/gost.tgz https://github.com/go-gost/gost/releases/download/v3.0.0/gost_3.0.0_linux_amd64.tar.gz \
 && tar -xzf /tmp/gost.tgz -C /usr/local/bin gost \
 && chmod +x /usr/local/bin/wireproxy /usr/local/bin/gost
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
CMD ["/entrypoint.sh"]
