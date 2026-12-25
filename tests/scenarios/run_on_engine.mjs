// Runs a command while the real engine is up: the unmodified code of a 4x-engine folder, on an empty
// database, with a clock that the tests set.
//
//     DATABASE_URL=... node run_on_engine.mjs <4x-engine folder> <command...>
//
// The command finds in its environment:
// - FOUR_X_ENGINE: the folder.
// - FOUR_X_ENGINE_URL: where the engine answers.
// - FOUR_X_ENGINE_CONTROL_URL: takes six requests.
//   - POST /state { nowMs, isBusy }: the engine lives at the moment `nowMs` from then on. While
//     `isBusy`, its database is locked, so that it runs into its own limit and answers that it is
//     busy.
//   - POST /world { packFolder }: opens a new world that plays with the content pack in this folder.
//     Every base that is founded from then on is in it. No event from before is left, because all
//     of them are for every world.
//   - POST /pack { packFolder }: starts the engine again with the pack in this folder, on the same
//     database. It has to be a newer version of the one that is played.
//   - POST /maintenance: runs the maintenance of the engine, which deletes the accounts whose day has
//     come.
//   - POST /event { templateId, startsAt, endsAt }: lets an event of the pack run. Without `endsAt`
//     it runs for as long as the pack says.
//   - POST /random { numbers }: the next random numbers of the engine, the first one first. After
//     them, and without any, it is chance. A new world has none.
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
const MAINTENANCE_TOKEN = "only for tests";

const [engineFolder, command, ...options] = process.argv.slice(2);
const databaseUrl = process.env.DATABASE_URL;
const engine = resolve(engineFolder);
const { createApp, cryptoRandom } = await import(pathToFileURL(join(engine, "modules/bootstrap/dist/app.js")));
const { Client } = createRequire(join(engine, "modules/persistence/package.json"))("pg");

let now = new Date();
let isLocked = false;
// The next random numbers. The engine takes one for every roll of a drop, and for some names.
let randomNumbers = [];

// The databases, by the folder of the pack that is played there. An engine takes no other pack for
// the same one.
const databases = new Map();
let databaseCount = 0;
// The engine that runs, and a connection to its database.
let packFolder = PACK_FOLDER;
let { app, locker } = await startEngine(0);
const engineUrl = `http://${LOCALHOST}:${app.server.address().port}`;

// With the pack in `packFolder`, at `port` or at any free one for 0.
async function startEngine(port) {
    if (!databases.has(packFolder)) {
        databases.set(packFolder, await createDatabase(`pack_${databaseCount++}`));
    }
    const url = databases.get(packFolder);
    await setDatabaseClock(url);
    // Nothing here asks the engine to compare its clock with its database's, which has another time,
    // or to look by itself for what has arrived. So neither happens.
    const app = await createApp({
        databaseUrl: url,
        contentPackDir: packFolder,
        authSecret: "only for tests",
        adminToken: ADMIN_TOKEN,
        maintenanceToken: MAINTENANCE_TOKEN,
        clock: { now: () => now },
        random: { below: (limit) => randomNumbers.shift() ?? cryptoRandom.below(limit) },
        databaseLimits: { lockMs: LOCK_MS },
        // Every scenario is a new player from the same address, and time stands still between
        // requests.
        authRequestsPerMinutePerIp: 0,
        authNewAccountsPerHourPerIp: 0,
        rateLimitWritesPerSecond: 0,
        rateLimitReadsPerSecond: 0,
        // The sockets of players who listen, see test_live.gd. Their timers and what goes from
        // one player to the other run in real time, whatever the clock above says.
        live: {},
    });
    await app.listen({ host: LOCALHOST, port });
    const locker = new Client({ connectionString: url });
    await locker.connect();
    return { app, locker };
}

async function createDatabase(name) {
    const client = new Client({ connectionString: databaseUrl });
    await client.connect();
    await client.query(`create database ${name}`);
    await client.end();

    const url = new URL(databaseUrl);
    url.pathname = name;
    return url.href;
}

// When a pack takes something out, the engine keeps that moment by the clock of its database, and by
// nothing else there. So a function of the same name stands before Postgres' own one.
async function setDatabaseClock(url) {
    const client = new Client({ connectionString: url });
    await client.connect();
    await client.query(`alter database ${client.database} set search_path = public, pg_catalog`);
    await client.query(
        `create or replace function public.clock_timestamp() returns timestamptz
        language sql as $$ select '${now.toISOString()}'::timestamptz $$`,
    );
    await client.end();
}

async function changePack(folder) {
    if (folder !== packFolder) {
        await restartEngine(folder);
    }
}

// An engine never goes back to an older version. So the pack before this one gets a new database when
// it is played the next time.
async function updatePack(folder) {
    databases.set(folder, databases.get(packFolder));
    databases.delete(packFolder);
    await restartEngine(folder);
}

async function restartEngine(folder) {
    const { port } = app.server.address();
    await locker.end();
    await app.close();
    packFolder = folder;
    isLocked = false;
    ({ app, locker } = await startEngine(port));
}

async function setState({ nowMs, isBusy }) {
    now = new Date(nowMs);
    if (isBusy !== isLocked) {
        await locker.query(isBusy ? "begin; lock table bases" : "rollback");
        isLocked = isBusy;
    }
}

// Does what an operator can.
async function operate(method, path, payload) {
    const answer = await app.inject({
        method,
        url: `/admin/${path}`,
        headers: { authorization: `Bearer ${ADMIN_TOKEN}` },
        payload,
    });
    if (answer.statusCode >= 300) {
        throw new Error(`The engine refuses ${method} ${path}: ${answer.statusCode}`);
    }
    return answer;
}

async function maintain() {
    const answer = await app.inject({
        method: "POST",
        url: "/maintenance/prune",
        headers: { authorization: `Bearer ${MAINTENANCE_TOKEN}` },
    });
    if (answer.statusCode >= 300 || answer.json().failedAccountDeletions > 0) {
        throw new Error(`The engine fails its maintenance: ${answer.statusCode} ${answer.body}`);
    }
}

async function openWorld() {
    randomNumbers = [];
    await deleteEvents();
    await operate("POST", "worlds");
}

// The engine only deletes an event that hasn't started, so it does so long before them all.
async function deleteEvents() {
    const present = now;
    now = new Date(0);
    const { windows } = (await operate("GET", "event-windows")).json();
    for (const { id } of windows) {
        await operate("DELETE", `event-windows/${id}`);
    }
    now = present;
}

// Whether the command has opened a world to play in.
let isPlayed = false;

const control = createServer(async (request, response) => {
    if (request.url === "/world") {
        await changePack((await json(request)).packFolder);
        await openWorld();
        isPlayed = true;
    } else if (request.url === "/pack") {
        await updatePack((await json(request)).packFolder);
    } else if (request.url === "/maintenance") {
        await maintain();
    } else if (request.url === "/event") {
        await operate("POST", "event-windows", await json(request));
    } else if (request.url === "/random") {
        randomNumbers.push(...(await json(request)).numbers);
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
