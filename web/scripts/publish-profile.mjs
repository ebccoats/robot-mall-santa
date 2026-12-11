import { existsSync, readFileSync } from "node:fs"
import { dirname, resolve } from "node:path"
import { fileURLToPath } from "node:url"
import { createFieldClient, FieldRefusal } from "@cultured_computer/sight"

const __dirname = dirname(fileURLToPath(import.meta.url))
const WEB_DIR = resolve(__dirname, "..")
const DEFAULT_SCENE_PATH = resolve(WEB_DIR, "..", "sight", "robot-mall-santa.scene.json")
const ENV_LOCAL_PATH = resolve(WEB_DIR, ".env.local")

function loadEnvLocal(filePath) {
  if (!existsSync(filePath)) return
  const lines = readFileSync(filePath, "utf8").split(/\r?\n/)
  for (const rawLine of lines) {
    const line = rawLine.trim()
    if (!line || line.startsWith("#")) continue
    const eq = line.indexOf("=")
    if (eq === -1) continue
    const key = line.slice(0, eq).trim()
    if (!key || key in process.env) continue
    let val = line.slice(eq + 1).trim()
    if (
      (val.startsWith('"') && val.endsWith('"')) ||
      (val.startsWith("'") && val.endsWith("'"))
    ) {
      val = val.slice(1, -1)
    }
    process.env[key] = val
  }
}

function parseArgs(argv) {
  const opts = {
    dryRun: false,
    status: false,
    profile: null,
    scene: null,
    idleMinutes: 2,
    turnsPerConversation: 50,
    conversationsPerDay: 100,
  }

  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i]
    if (arg === "--dry-run") {
      opts.dryRun = true
    } else if (arg === "--status") {
      opts.status = true
    } else if (arg === "--profile") {
      opts.profile = argv[++i]
    } else if (arg === "--scene") {
      opts.scene = argv[++i]
    } else if (arg === "--idle-minutes") {
      opts.idleMinutes = Number(argv[++i])
    } else if (arg === "--turns") {
      opts.turnsPerConversation = Number(argv[++i])
    } else if (arg === "--conversations-per-day") {
      opts.conversationsPerDay = Number(argv[++i])
    } else if (arg === "--help" || arg === "-h") {
      console.log(`Usage: node scripts/publish-profile.mjs [options]

Options:
  --profile <name>               Sight profile name (default: SIGHT_PROFILE or "robot-mall-santa")
  --scene <path>                 Path to scene JSON (default: ../sight/robot-mall-santa.scene.json)
  --dry-run                      Validate against Sight without saving
  --status                       Print the current live profile metadata and exit
  --idle-minutes <n>             Idle expiry in minutes (default: 2)
  --turns <n>                    Turns per conversation cap (default: 50)
  --conversations-per-day <n>    Daily conversation cap (default: 100)
`)
      process.exit(0)
    } else {
      throw new Error(`Unknown argument: ${arg}`)
    }
  }
  return opts
}

loadEnvLocal(ENV_LOCAL_PATH)

const opts = parseArgs(process.argv.slice(2))
const apiKey = process.env.SIGHT_API_KEY?.trim()
if (!apiKey) {
  console.error("Error: SIGHT_API_KEY is not set. Add it to web/.env.local or export it in your shell.")
  process.exit(1)
}

const profile = (opts.profile ?? process.env.SIGHT_PROFILE ?? "robot-mall-santa").trim()
const endpoint = process.env.SIGHT_ENDPOINT?.trim() || undefined
const field = createFieldClient({ apiKey, ...(endpoint ? { endpoint } : {}) })

async function main() {
  let existing = null
  try {
    existing = await field.profiles.get(profile)
  } catch (err) {
    const isNotFound =
      err instanceof FieldRefusal && (err.code === "no_such_profile" || err.status === 404)
    if (!isNotFound) {
      throw err
    }
  }

  if (opts.status) {
    if (!existing) {
      console.log(`Profile "${profile}" does not exist yet.`)
      process.exit(1)
    }
    console.log(JSON.stringify(existing, null, 2))
    return
  }

  const scenePath = opts.scene ? resolve(process.cwd(), opts.scene) : DEFAULT_SCENE_PATH
  const sceneText = readFileSync(scenePath, "utf8")
  JSON.parse(sceneText) // fail fast on invalid JSON

  const putOptions = {
    idleMinutes: opts.idleMinutes,
    turnsPerConversation: opts.turnsPerConversation,
    conversationsPerDay: opts.conversationsPerDay,
    ...(opts.dryRun ? { dryRun: true } : {}),
    ...(existing?.etag ? { ifMatch: existing.etag } : existing ? {} : { ifNoneMatch: "*" }),
  }

  const action = opts.dryRun ? "Dry-run validating" : existing ? "Updating" : "Creating"
  console.log(`${action} profile "${profile}" from ${scenePath}...`)

  const result = await field.profiles.putScene(profile, sceneText, putOptions)

  console.log(
    JSON.stringify(
      {
        profile: result.profile,
        outcome: result.outcome,
        dryRun: result.dryRun ?? false,
        changed: result.changed,
        version: result.version,
        runtime: result.runtime,
        limits: result.limits,
        safeguards: result.safeguards,
        connection: result.connection,
        refused: result.refused,
        etag: result.etag,
      },
      null,
      2
    )
  )

  if (Array.isArray(result.refused) && result.refused.length > 0) {
    console.warn("Warning: Sight refused one or more scene sections. Inspect `refused` above.")
  }
}

main().catch((err) => {
  if (err instanceof FieldRefusal) {
    console.error(`Sight refused request (HTTP ${err.status}, code=${err.code ?? "none"}): ${err.message}`)
    if (err.body) {
      console.error(JSON.stringify(err.body, null, 2))
    }
    process.exit(1)
  }
  console.error(err)
  process.exit(1)
})
