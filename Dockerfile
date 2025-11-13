# Multi-stage Dockerfile for GetTasksTodoMicroservice (FastAPI)
# - Builder stage creates wheels for Python dependencies (handles packages like pyodbc)
# - Runtime stage installs only runtime packages and runs the app as a non-root user

#########################
# 1) Builder stage
#########################
FROM python:3.11-slim AS builder

# Install build dependencies needed to compile some Python packages (pyodbc, cryptography, etc.)
RUN apt-get update \
    && apt-get install -y --no-install-recommends build-essential gcc g++ unixodbc-dev ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /wheels

# Copy only requirements and build wheels to speed up caching
COPY requirements.txt ./
RUN python -m pip install --upgrade pip wheel setuptools \
    && pip wheel -r requirements.txt -w /wheels

#########################
# 2) Runtime stage
#########################
FROM python:3.11-slim AS runtime

# Install only the runtime system dependency for ODBC
RUN apt-get update \
    && apt-get install -y --no-install-recommends unixodbc ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Create a non-root user and group
ARG USERNAME=app
ARG UID=1000
ARG GID=1000
RUN groupadd -g ${GID} ${USERNAME} || true \
    && useradd -m -u ${UID} -g ${GID} ${USERNAME} || true

ENV PYTHONUNBUFFERED=1
WORKDIR /app

# Copy wheels from the builder stage and application code
COPY --from=builder /wheels /wheels
COPY . /app

# Install Python dependencies from local wheels (no network required)
RUN python -m pip install --upgrade pip \
    && pip install --no-index --find-links=/wheels -r requirements.txt \
    && chown -R ${UID}:${GID} /app

# Switch to the non-root user
USER ${USERNAME}

# App listens on 8000 by convention for uvicorn
ENV PORT=8000
EXPOSE 8000

# Run the FastAPI app with uvicorn
CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8000"]
