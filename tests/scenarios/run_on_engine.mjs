// Runs a command while the real engine is up: the unmodified code of a 4x-engine folder, on an empty
// database, with a clock that the tests set.
//
//     DATABASE_URL=... node run_on_engine.mjs <4x-engine folder> <command...>
//
// The command finds in its environment:
// - FOUR_X_ENGINE: the folder.
// - FOUR_X_ENGINE_URL: where the engine answers.
// - FOUR_X_ENGINE_CONTROL_URL: takes two requests.
//   - POST /state { nowMs, isBusy }: the engine lives at the moment `nowMs` from then on. While
//     `isBusy`, its database is locked, so that it runs into its own limit and answers that it is
//     busy.
//   - POST /world: opens a new world. Every base that is founded from then on is in it.
import { spawn } from "node:child_process";
import { once } from "node:events";
import { createServer } from "node:http";
import { createRequire } from "node:module";
import { join, resolve } from "node:path";
import { json } from "node:stream/consumers";
import { pathToFileURL } from "node:url";

const LOCALHOST = "127.0.0.1";
const PACK_FOLDER = resolve(import.meta.dirname, "../content");

// How long a request of a busy engine waits for the database before it gives up.
const LOCK_MS = 100;
const LONGEST_RUN_MS = 10 * 60 * 1000;

const ADMIN_TOKEN = "only for tests";

const [engineFolder, command, ...options] = process.argv.slice(2);
const databaseUrl = process.env.DATABASE_URL;
const engine = resolve(engineFolder);
const { createApp } = await import(pathToFileURL(join(engine, "modules/bootstrap/dist/app.js")));
const { Client } = createRequire(join(engine, "modules/persistence/package.json"))("pg");

let now = new Date();
const app = await createApp({
    databaseUrl,
    contentPackDir: PACK_FOLDER,
    authSecret: "only for tests",
    adminToken: ADMIN_TOKEN,
    clock: { now: () => now },
    databaseLimits: { lockMs: LOCK_MS },
    // Every scenario is a new player from the same address, and time stands still between requests.
    authRequestsPerMinutePerIp: 0,
    authNewAccountsPerHourPerIp: 0,
    rateLimitWritesPerSecond: 0,
    rateLimitReadsPerSecond: 0,
});
const engineUrl = await app.listen({ host: LOCALHOST, port: 0 });

const locker = new Client({ connectionString: databaseUrl });
await locker.connect();
let isLocked = false;

async function setState({ nowMs, isBusy }) {
    now = new Date(nowMs);
    if (isBusy !== isLocked) {
        await locker.query(isBusy ? "begin; lock table bases" : "rollback");
        isLocked = isBusy;
    }
}

async function openWorld() {
    const { statusCode } = await app.inject({
        method: "POST",
        url: "/admin/worlds",
        headers: { authorization: `Bearer ${ADMIN_TOKEN}` },
    });
    if (statusCode !== 201) {
        throw new Error(`The engine opens no world: ${statusCode}`);
    }
}

// Whether the command has opened a world to play in.
let isPlayed = false;

const control = createServer(async (request, response) => {
    if (request.url === "/world") {
        await openWorld();
        isPlayed = true;
    } else {
        await setState(await json(request));
    }
    response.setHeader("content-type", "application/json").end("{}");
});
control.listen(0, LOCALHOST);
await once(control, "listening");

const running = spawn(command, options, {
    stdio: "inherit",
    timeout: LONGEST_RUN_MS,
    env: {
        ...process.env,
        FOUR_X_ENGINE: engine,
        FOUR_X_ENGINE_URL: engineUrl,
        FOUR_X_ENGINE_CONTROL_URL: `http://${LOCALHOST}:${control.address().port}`,
    },
});
const [exitCode] = await once(running, "exit");

control.close();
await locker.end();
await app.close();
process.exitCode = exitCode ?? 1;
if (!isPlayed) {
    console.error("Nothing was played on the engine.");
    process.exitCode = 1;
}
