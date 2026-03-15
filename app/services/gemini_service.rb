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

    @chunk_embeddings = @chunks.map do |chunk|
      begin
        get_embedding(chunk)
      rescue => e
        Rails.logger.error("Embedding generation failed: #{e.message}")
        nil
      end
    end.compact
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

    Rails.logger.info("Gemini Embedding Response: #{json}")

    if json["embedding"] && json["embedding"]["values"]
      json["embedding"]["values"]
    else
      Rails.logger.error("Embedding API error: #{json}")
      raise "Embedding generation failed"
    end

  rescue => e
    Rails.logger.error("Embedding Error: #{e.message}")

    # fallback vector (prevents crash)
    Array.new(768, 0.0)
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
    return [] if q_embedding.nil?

    scores = @chunk_embeddings.each_with_index.map do |emb, i|
      next if emb.nil?

      score = cosine_similarity(q_embedding, emb)
      [@chunks[i], score]
    end.compact

    scores.sort_by { |_, score| -score }
          .first(top_k)
          .map(&:first)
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

    Rails.logger.info("Gemini Chat Response: #{json}")

    json.dig("candidates", 0, "content", "parts", 0, "text") ||
      "⚠️ AI service temporarily unavailable."

  rescue => e
    Rails.logger.error("Gemini Chat Error: #{e.message}")

    "⚠️ AI service temporarily unavailable. Please try again later."
  end
end
