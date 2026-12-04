FROM node:24-alpine
WORKDIR /app
COPY package.json ./
RUN npm install --omit=dev --no-audit --no-fund
COPY server.mjs apple.mjs ticket.mjs passes.mjs cli.mjs people.mjs signin.mjs svc.mjs gates.mjs invites.mjs press.mjs links.mjs support.mjs ./
USER node
CMD ["node", "server.mjs"]
