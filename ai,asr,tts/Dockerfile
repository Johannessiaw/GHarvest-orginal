FROM node:22-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends python3 python3-pip ffmpeg \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY package*.json ./
RUN npm ci
COPY requirements-speech.txt ./
RUN python3 -m pip install --break-system-packages --no-cache-dir -r requirements-speech.txt
COPY . .
RUN npm run build

ENV PORT=3001
ENV PYTHON_EXECUTABLE=/usr/bin/python3
EXPOSE 3001
CMD ["npm", "start"]
