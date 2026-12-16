# The trial program, from relay/ (docker-compose.yml): the server's part as it is, and the robot.
FROM node:24-alpine
WORKDIR /app/verifier
# As in the checks: the very versions that the tests run with.
COPY verifier/package.json verifier/pnpm-lock.yaml ./
RUN corepack enable && pnpm install --prod --frozen-lockfile
COPY verifier/box.mjs verifier/boxlink.mjs ./
COPY trial/trial.mjs trial/link.mjs trial/compare.mjs /app/trial/
USER node
WORKDIR /app/trial
CMD ["node", "trial.mjs"]
