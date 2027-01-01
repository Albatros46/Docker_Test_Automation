# Runs as root: the Docker socket is root:root 660 on Docker Desktop (docker-outside-of-docker, local only)
FROM docker:29.10.2-cli@sha256:cc8dfc3346c62e18fef4a763004e6a4a09edbe23c2796b5a531bc416fea27439 AS dockercli

FROM debian@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979

ENV KUBECONFIG=/root/.kube/config
WORKDIR /work

RUN apt-get update && \
    apt-get install --no-install-recommends -y ca-certificates curl bash python3 tar gzip && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

COPY --from=dockercli /usr/local/bin/docker /usr/local/bin/docker

RUN curl -fsSL -o /usr/local/bin/kind https://github.com/kubernetes-sigs/kind/releases/download/v0.33.0/kind-linux-amd64 && \
    echo "aee6151561422756b764a4ae28e7f44cda5af5a9eead3cc9985112b1de8d8e0d  /usr/local/bin/kind" | sha256sum -c - && \
    chmod 0755 /usr/local/bin/kind

RUN curl -fsSL -o /usr/local/bin/kubectl https://dl.k8s.io/release/v1.37.4/bin/linux/amd64/kubectl && \
    echo "dbb78632a3ce9f64c5dbe98bf4200d3063ef67f806745cdf95caf0e1497f4ca8  /usr/local/bin/kubectl" | sha256sum -c - && \
    chmod 0755 /usr/local/bin/kubectl

RUN curl -fsSL -o /tmp/helm.tar.gz https://get.helm.sh/helm-v4.3.3-linux-amd64.tar.gz && \
    echo "6cdf79e68da335e67f615c89c9ff090ff4733dbfef5ee8fd5f93ffbdd7460656  /tmp/helm.tar.gz" | sha256sum -c - && \
    tar -xzf /tmp/helm.tar.gz -C /tmp && \
    mv /tmp/linux-amd64/helm /usr/local/bin/helm && \
    rm -rf /tmp/helm.tar.gz /tmp/linux-amd64

CMD ["bash"]
