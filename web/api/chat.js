import { randomUUID } from "node:crypto"
import { createFieldClient, FieldRefusal } from "@cultured_computer/sight"

const MAX_MESSAGE_LENGTH = 500
const REQUEST_TIMEOUT_MS = 25_000
const OPAQUE_ID_RE = /^[A-Za-z0-9._:-]{1,200}$/
const AUTO_ROTATE_REASONS = new Set(["idle", "turn_cap"])

function parseBody(rawBody) {
  if (!rawBody) return {}
  if (typeof rawBody === "string") {
    try {
      return JSON.parse(rawBody)
    } catch {
      return {}
    }
  }
  return typeof rawBody === "object" ? rawBody : {}
}

function sanitizeOpaqueId(value) {
  if (typeof value !== "string") return null
  const trimmed = value.trim()
  return OPAQUE_ID_RE.test(trimmed) ? trimmed : null
}

function extractNotices(notices) {
  if (!Array.isArray(notices)) return []
  const result = []
  for (const item of notices) {
    const text = typeof item === "string" ? item : item?.text
    if (typeof text === "string" && text.trim()) {
      result.push(text.trim())
    }
  }
  return result
}

function isOriginAllowed(req) {
  const configured = process.env.ALLOWED_ORIGIN?.trim()
  if (!configured) return true
  const origin = req.headers?.origin
  if (!origin) return true
  const allowed = configured
    .split(",")
    .map((entry) => entry.trim())
    .filter(Boolean)
  return allowed.includes(origin)
}

async function sendOrStartTurn(field, profile, conversationId, userId, message, signal) {
  try {
    return await field.turns.send(profile, {
      conversation: conversationId,
      message,
      signal,
    })
  } catch (err) {
    if (err instanceof FieldRefusal && err.code === "no_such_conversation") {
      await field.conversations.start(profile, {
        conversation: conversationId,
        user: userId,
        signal,
      })
      return await field.turns.send(profile, {
        conversation: conversationId,
        message,
        signal,
      })
    }
    throw err
  }
}

function respondForFieldRefusal(err, res) {
  const notices = extractNotices(err.notices)

  if (err.code === "conversation_conflict" || err.code === "conversation_unknown") {
    res.status(409).json({
      error: "Conversation reset required. Please try again.",
      reset: true,
      resetReason: err.code,
      notices,
    })
    return
  }

  if (err.code === "busy") {
    res.status(409).json({
      error: "Santa is still thinking. Try again in a moment.",
      notices,
    })
    return
  }

  if (err.code === "rate_limited" || err.code === "daily_cap") {
    if (err.retryAfter !== null) {
      res.setHeader("Retry-After", String(err.retryAfter))
    }
    res.status(429).json({
      error: "Santa is busy right now. Please try again shortly.",
      notices,
    })
    return
  }

  if (
    err.code === "provider_error" ||
    err.code === "provider_timeout" ||
    err.code === "turn_failed"
  ) {
    console.error("[chat] Sight turn failure", {
      status: err.status,
      code: err.code,
      reason: err.reason,
      message: err.message,
    })
    res.status(502).json({
      error: "Santa glitched for a second. Try again.",
      notices,
    })
    return
  }

  console.error("[chat] Sight Field refusal", {
    status: err.status,
    code: err.code,
    reason: err.reason,
    message: err.message,
  })
  res.status(503).json({
    error: "Santa's workshop is temporarily offline.",
    notices,
  })
}

export default async function handler(req, res) {
  if (req.method !== "POST") {
    res.status(405).json({ error: "POST only" })
    return
  }

  if (!isOriginAllowed(req)) {
    res.status(403).json({ error: "Origin not allowed" })
    return
  }

  const apiKey = process.env.SIGHT_API_KEY?.trim()
  if (!apiKey) {
    res.status(500).json({ error: "SIGHT_API_KEY is not set" })
    return
  }

  const profile = (process.env.SIGHT_PROFILE ?? "robot-mall-santa").trim()
  if (!profile) {
    res.status(500).json({ error: "SIGHT_PROFILE is not set" })
    return
  }

  const body = parseBody(req.body)
  const message = String(body?.message ?? "").slice(0, MAX_MESSAGE_LENGTH).trim()
  if (!message) {
    res.status(400).json({ error: "Empty message" })
    return
  }

  const conversationId = sanitizeOpaqueId(body?.conversationId) ?? randomUUID()
  const userId = sanitizeOpaqueId(body?.userId) ?? `anon-${conversationId}`
  const endpoint = process.env.SIGHT_ENDPOINT?.trim() || undefined

  const field = createFieldClient({
    apiKey,
    ...(endpoint ? { endpoint } : {}),
  })
  const signal = AbortSignal.timeout(REQUEST_TIMEOUT_MS)

  try {
    const answer = await sendOrStartTurn(field, profile, conversationId, userId, message, signal)
    res.status(200).json({
      text: answer.reply ?? "",
      notices: extractNotices(answer.notices),
      conversationId,
      turnIndex: answer.turnIndex ?? null,
      reset: false,
      resetReason: null,
      ended: false,
    })
  } catch (err) {
    if (err instanceof FieldRefusal && err.code === "conversation_ended") {
      const reason = err.reason ?? "ended"
      const refusalNotices = extractNotices(err.notices)

      if (AUTO_ROTATE_REASONS.has(reason)) {
        const nextConversationId = randomUUID()
        try {
          await field.conversations.start(profile, {
            conversation: nextConversationId,
            user: userId,
            signal,
          })
          const rotatedAnswer = await field.turns.send(profile, {
            conversation: nextConversationId,
            message,
            signal,
          })
          res.status(200).json({
            text: rotatedAnswer.reply ?? "",
            notices: [...refusalNotices, ...extractNotices(rotatedAnswer.notices)],
            conversationId: nextConversationId,
            turnIndex: rotatedAnswer.turnIndex ?? 0,
            reset: true,
            resetReason: reason,
            ended: false,
          })
          return
        } catch (rotateErr) {
          if (rotateErr instanceof FieldRefusal) {
            respondForFieldRefusal(rotateErr, res)
            return
          }
          if (rotateErr?.name === "TimeoutError" || rotateErr?.name === "AbortError") {
            res.status(504).json({ error: "Santa took too long to answer. Try again." })
            return
          }
          console.error("[chat] Unexpected error rotating Sight conversation", rotateErr)
          res.status(502).json({ error: "Could not reach Santa right now." })
          return
        }
      }

      res.status(200).json({
        text: "",
        notices: refusalNotices,
        conversationId: null,
        turnIndex: err.turnIndex ?? null,
        reset: true,
        resetReason: reason,
        ended: true,
      })
      return
    }

    if (err instanceof FieldRefusal) {
      respondForFieldRefusal(err, res)
      return
    }

    if (err?.name === "TimeoutError" || err?.name === "AbortError") {
      res.status(504).json({ error: "Santa took too long to answer. Try again." })
      return
    }

    console.error("[chat] Unexpected error calling Sight", err)
    res.status(502).json({ error: "Could not reach Santa right now." })
  }
}
