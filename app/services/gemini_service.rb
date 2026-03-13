require "pdf-reader"
require "net/http"
require "json"
require "numo/narray"

class GeminiService
  GEMINI_API_KEY = Rails.application.credentials.dig(:gemini, :api_key) || ENV["GEMINI_API_KEY"]
  EMBED_MODEL = "gemini-embedding-001"
  CHAT_MODEL = "gemini-2.5-flash"

  attr_reader :chunks, :chunk_embeddings

  def initialize(pdf_path)
    text = load_pdf(pdf_path)
    @chunks = chunk_text(text)
    @chunk_embeddings = @chunks.map { |chunk| get_embedding(chunk) }
  end

  # =====================
  # LOAD PDF
  # =====================
  def load_pdf(path)
    reader = PDF::Reader.new(path)
    text = ""

    reader.pages.each do |page|
      text += page.text + "\n"
    end

    text
  end

  # =====================
  # CHUNK TEXT
  # =====================
  def chunk_text(text, chunk_size = 500, overlap = 100)
    chunks = []
    start_index = 0

    while start_index < text.length
      chunk = text[start_index, chunk_size]
      chunks << chunk
      start_index += (chunk_size - overlap)
    end

    chunks
  end

  # =====================
  # GEMINI EMBEDDING
  # =====================
  def get_embedding(text)
    uri = URI("https://generativelanguage.googleapis.com/v1beta/models/#{EMBED_MODEL}:embedContent?key=#{GEMINI_API_KEY}")

    body = {
      content: {
        parts: [{ text: text }]
      }
    }

    response = Net::HTTP.post(
      uri,
      body.to_json,
      "Content-Type" => "application/json"
    )

    json = JSON.parse(response.body)
    json["embedding"]["values"]
  end

  # =====================
  # COSINE SIMILARITY
  # =====================
  def cosine_similarity(a, b)
    a = Numo::DFloat[*a]
    b = Numo::DFloat[*b]

    (a.dot(b)) / (Math.sqrt(a.dot(a)) * Math.sqrt(b.dot(b)))
  end

  # =====================
  # RETRIEVE CHUNKS
  # =====================
  def retrieve_chunks(question, top_k = 3)
    q_embedding = get_embedding(question)

    scores = @chunk_embeddings.each_with_index.map do |emb, i|
      score = cosine_similarity(q_embedding, emb)
      [@chunks[i], score]
    end

    scores.sort_by { |_, score| -score }.first(top_k).map(&:first)
  end

  # =====================
  # ASK GEMINI
  # =====================
  def ask_pdf(question)
    relevant_chunks = retrieve_chunks(question)
    context = relevant_chunks.join("\n\n")

    prompt = <<~PROMPT
      You are an AI assistant that answers questions using a document.

      Rules:
      - Use ONLY the context provided below.
      - Do NOT invent information.
      - If the answer is not present in the context, reply with:
        "I don't know based on the provided document."

      Response Formatting Rules:
      1. Always return the answer in clean Markdown.
      2. Start with a short summary (1–2 sentences).
      3. If multiple items exist, present them as bullet points.
      4. If structured or comparable data exists, present it in a Markdown table.
      5. Keep answers concise and easy to read.
      6. Use headings when helpful.

      Context:
      #{context}

      Question:
      #{question}

      Answer in Markdown:
    PROMPT

    uri = URI("https://generativelanguage.googleapis.com/v1beta/models/#{CHAT_MODEL}:generateContent?key=#{GEMINI_API_KEY}")

    body = {
      contents: [
        {
          parts: [
            { text: prompt }
          ]
        }
      ]
    }

    response = Net::HTTP.post(
      uri,
      body.to_json,
      "Content-Type" => "application/json"
    )
    json = JSON.parse(response.body)
    p "Response from Gemini: #{json}"
    json.dig("candidates", 0, "content", "parts", 0, "text") || "No response from Gemini"
  end
end
