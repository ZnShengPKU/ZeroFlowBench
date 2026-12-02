# Development image only. Freeze the base image digest before formal experiments.
FROM public.ecr.aws/docker/library/python:3.12.12-slim@sha256:f3fa41d74a768c2fce8016b98c191ae8c1bacd8f1152870a3f9f87d350920b7c
WORKDIR /opt/flowbench
COPY requirements.lock ./
RUN pip install --no-cache-dir --require-hashes -r requirements.lock
COPY flowbench ./flowbench
ENV PYTHONPATH=/opt/flowbench PYTHONDONTWRITEBYTECODE=1 HOME=/tmp
USER 65534:65534
ENTRYPOINT []
