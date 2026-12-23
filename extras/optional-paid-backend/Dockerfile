FROM node:22-alpine
WORKDIR /app
COPY package.json ./
COPY src ./src
COPY data/broadcast-rights.json ./data/broadcast-rights.json
ENV NODE_ENV=production PORT=8080 DATA_DIR=/data
VOLUME ["/data"]
EXPOSE 8080
CMD ["sh", "-c", "cp -n /app/data/broadcast-rights.json /data/ 2>/dev/null; node src/server.js"]
