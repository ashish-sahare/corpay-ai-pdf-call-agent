require "net/http"
require "json"
require "base64"

class VoiceGeminiService
  GEMINI_API_KEY = Rails.application.credentials.dig(:gemini, :api_key) || ENV["GEMINI_API_KEY"]

  # =====================
  # SPEECH TO TEXT
  # =====================
  def self.speech_to_text(file_path)
    audio_base64 = Base64.strict_encode64(File.read(file_path))

    uri = URI("https://speech.googleapis.com/v1/speech:recognize?key=#{GEMINI_API_KEY}")
    body = {
      config: { encoding: "LINEAR16", sampleRateHertz: 44100, languageCode: "en-US" },
      audio: { content: audio_base64 }
    }

    response = Net::HTTP.post(uri, body.to_json, "Content-Type" => "application/json")
    json = JSON.parse(response.body)
    json.dig("results", 0, "alternatives", 0, "transcript")
  end

  # =====================
  # CLEAN TRANSCRIPT USING LLM
  # =====================
  def self.clean_transcript(raw_text)
    chat_model = "gemini-2.5-flash"
    uri = URI("https://generativelanguage.googleapis.com/v1beta/models/#{chat_model}:generateContent?key=#{GEMINI_API_KEY}")
    prompt = <<~PROMPT
      You are a transcription assistant.
      Clean up the transcript below into a single coherent question.
      Remove filler words and fix grammar.

      Transcript:
      #{raw_text}
    PROMPT

    body = { contents: [{ parts: [{ text: prompt }] }] }
    response = Net::HTTP.post(uri, body.to_json, "Content-Type" => "application/json")
    json = JSON.parse(response.body)
    json["candidates"][0]["content"]["parts"][0]["text"]
  end
end
