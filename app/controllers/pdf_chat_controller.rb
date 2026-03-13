class PdfChatController < ApplicationController
  def index; end
  def landing; end
  def incoming_call_voice; end
  def outgoing_call_voice; end

  def ask
    ip = request.remote_ip
    key = "ask_limit:#{ip}"

    count = Rails.cache.read(key) || 0

    if count >= 3
      @answer = "⚠️ Daily limit reached. Please try again tomorrow."
      @question_text = params[:question]

      respond_to do |format|
        format.turbo_stream
        format.html { render :index }
      end
      return
    end

    Rails.cache.write(key, count + 1, expires_in: 1.day)

    uploaded_file = params[:pdf]
    question = params[:question]

    file_path = save_pdf(uploaded_file)
    service = GeminiService.new(file_path)

    @answer = service.ask_pdf(question)
    @question_text = question

    respond_to do |format|
      format.turbo_stream
      format.html { render :index }
    end
  end

  def ask_voice
    uploaded_pdf = params[:pdf]
    uploaded_audio = params[:audio]

    pdf_path = uploaded_pdf.present? ? save_pdf(uploaded_pdf) : nil
    audio_path = save_audio(uploaded_audio)

    # Gemini STT + clean transcript
    raw_transcript = VoiceGeminiService.speech_to_text(audio_path)
    @question_text = VoiceGeminiService.clean_transcript(raw_transcript)

    service = GeminiService.new(pdf_path)
    @answer = service.ask_pdf(@question_text)

    respond_to do |format|
      format.turbo_stream
      format.html { render :index }
    end
  end

  private

  def save_pdf(file)
    path = Rails.root.join("tmp", file.original_filename)
    File.open(path, "wb") { |f| f.write(file.read) }
    path
  end

  def save_audio(file)
    path = Rails.root.join("tmp", file.original_filename)
    File.open(path, "wb") { |f| f.write(file.read) }
    path
  end
end

  # def ask
  #   uploaded_file = params[:pdf]
  #   question = params[:question]

  #   unless uploaded_file.content_type == "application/pdf"
  #     flash[:alert] = "Please upload a valid PDF file."
  #     redirect_to root_path and return
  #   end

  #   file_path = Rails.root.join("tmp", uploaded_file.original_filename)
  #   File.open(file_path, "wb") { |f| f.write(uploaded_file.read) }

  #   service = GeminiService.new(file_path)
  #   @answer = service.ask_pdf(question)

  #   respond_to do |format|
  #     format.html { render :index } # fallback if JS disabled
  #     format.turbo_stream
  #   end
  # end

  # def speak
  #   audio = VoiceGeminiService.text_to_speech(params[:text])

  #   respond_to do |format|
  #     format.html { render :index } # fallback if JS disabled
  #     format.turbo_stream
  #   end
  # end

# end
