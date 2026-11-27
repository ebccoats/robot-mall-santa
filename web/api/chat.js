export default async function handler(req, res) {
    if (req.method !== "POST") {
        res.status(405).json({ error: "POST only" })
        return
    }

    const apiKey = process.env.GEMINI_API_KEY
    if (!apiKey) {
        res.status(500).json({ error: "GEMINI_API_KEY is not set" })
        return
    }

    const message = String(req.body?.message ?? "").slice(0, 500).trim()
    if (!message) {
        res.status(400).json({ error: "Empty message" })
        return
    }

    const history = Array.isArray(req.body?.history) ? req.body.history.slice(-8) : []
    const contents = []
    for (const turn of history) {
        const text = String(turn?.text ?? "").slice(0, 500).trim()
        if (!text) continue
        contents.push({
            role: turn?.role === "model" ? "model" : "user",
            parts: [{ text }],
        })
    }
    contents.push({ role: "user", parts: [{ text: message }] })


    const model = "gemini-3.5-flash-lite"
    const response = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-goog-api-key": apiKey,
      },
      body: JSON.stringify({
        systemInstruction: {
          parts: [{
            text: "You are a character in a small pixel game, robot Santa Claus copies of whom have been deployed to all the malls. Reply in two short sentences.",
          }],
        },
        contents,
      }),
    }
  )

    const data = await response.json()
    const text = data?.candidates?.[0]?.content?.parts?.map((part) => part.text ?? "").join("") ?? ""

    if (!response.ok || !text) {
        const reason = data?.error?.message || "No reply"
        res.status(502).json({ error: reason })
        return
    }

    res.status(200).json({ text })
        
}
