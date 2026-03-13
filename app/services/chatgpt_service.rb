require "pdf-reader"
require "numo/narray"
require "openai"

class ChatgptService
 CHATGPT_API_KEY = Rails.application.credentials.dig(:chatgpt, :access_token) || ENV["CHATGPT_API_KEY"]
 CHATGPT_ORG_ID = Rails.application.credentials.dig(:chatgpt, :org_id) || ENV["CHATGPT_ORG_ID"]
 EMBED_MODEL = "text-embedding-4-small"
 CHAT_MODEL = "gpt-4.1-mini"

  attr_reader :chunks, :chunk_embeddings

  def initialize(pdf_path)

    @client = OpenAI::Client.new(
      access_token:CHATGPT_API_KEY,
      organization_id: CHATGPT_ORG_ID
    )

    text = load_pdf(pdf_path)

    @chunks = chunk_text(text)

    @chunk_embeddings = get_embeddings(@chunks)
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
  def chunk_text(text, chunk_size = 1000, overlap = 200)
    chunks = []
    start_index = 0

    while start_index < text.length
      chunk = text[start_index, chunk_size]

      cleaned = chunk.strip
      chunks << cleaned unless cleaned.empty?

      start_index += (chunk_size - overlap)
    end

    chunks
  end

  # =====================
  # BATCH EMBEDDINGS
  # =====================
  def get_embeddings(texts)
    debugger
    response = @client.embeddings(
      parameters: {
        model: EMBED_MODEL,
        input: texts
      }
    )
    debugger
    response["data"].map { |e| e["embedding"] }

  rescue => e
    Rails.logger.error("Embedding error: #{e}")
    []
  end

  # =====================
  # QUESTION EMBEDDING
  # =====================
  def get_embeddings(texts)
    response = @client.embeddings(
      parameters: {
        model: EMBED_MODEL,
        input: texts
      }
    )

    return [] unless response["data"]

    response["data"].map { |e| e["embedding"] }

  rescue => e
    Rails.logger.error("Embedding error: #{e.message}")
    []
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
  # RETRIEVE MOST RELEVANT CHUNKS
  # =====================
  def retrieve_chunks(question, top_k = 5)
    q_embedding = get_embedding(question)

    scores = @chunk_embeddings.each_with_index.map do |emb, i|
      score = cosine_similarity(q_embedding, emb)
      [@chunks[i], score]
    end

    scores.sort_by { |_, score| -score }
          .first(top_k)
          .map(&:first)
  end

  # =====================
  # ASK CHATGPT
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

    response = @client.chat(
      parameters: {
        model: CHAT_MODEL,
        messages: [
          {
            role: "system",
            content: "You answer questions using document context."
          },
          {
            role: "user",
            content: prompt
          }
        ],
        temperature: 0.2
      }
    )
    p "Response from ChatGPT: #{response}"

    response.dig("choices", 0, "message", "content") || "No response from ChatGPT"

  rescue => e
    Rails.logger.error("ChatGPT error: #{e}")
    "AI request failed."
  end

end
