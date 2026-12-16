# The trial program, from relay/ (docker-compose.yml): the server's part as it is, and the robot.
FROM node:24-alpine
WORKDIR /app/verifier
COPY verifier/package.json ./
RUN npm install --omit=dev --no-audit --no-fund
COPY verifier/box.mjs verifier/boxlink.mjs ./
COPY trial/trial.mjs trial/link.mjs trial/compare.mjs /app/trial/
USER node
WORKDIR /app/trial
CMD ["node", "trial.mjs"]
