FROM node:20-alpine

RUN apk add --no-cache git && \
    wget -O /usr/bin/dumb-init https://github.com/Yelp/dumb-init/releases/download/v1.2.5/dumb-init_1.2.5_x86_64 \
  && chmod +x /usr/bin/dumb-init
ENTRYPOINT ["/usr/bin/dumb-init", "--"]

WORKDIR /build

# Install deps first (layer caching)
COPY package*.json ./
RUN npm ci || npm i

# Copy rest of project
COPY . .

# Build TS -> JS
RUN npm run build

# Start app
CMD ["npm", "start"]