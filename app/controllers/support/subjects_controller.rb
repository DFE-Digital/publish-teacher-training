# frozen_string_literal: true

module Support
  class SubjectsController < ApplicationController
    before_action :assign_subject, only: %i[show edit update]

    def index
      @pagy, @subjects = pagy(filtered_subjects)
    end

    def suggest
      query = params[:query].to_s.strip

      subjects = if query.length < 3
                   []
                 else
                   matching_subjects(Subject.all, query)
                     .order(:subject_name)
                     .limit(10)
                     .map do |subject|
                       {
                         code: subject.subject_code,
                         name: subject.subject_name,
                       }
                     end
                 end

      render json: subjects
    end

    def show; end

    def edit; end

    def update
      DataHub::Subjects::UpdateMatchSynonyms.new(subject: @subject, synonyms:).call

      redirect_to support_subject_path(@subject),
                  flash: { success: t("support.subjects.synonyms_updated") }
    end

  private

    def assign_subject
      @subject = Subject.find(params[:id])
    end

    def filtered_subjects
      scope = Subject
        .order(subject_name: :asc)
        .includes(:subject_group)

      selected_subject = subject_selected_from_autocomplete

      if selected_subject.present?
        scope = scope.where(id: selected_subject.id)
      elsif filter_params[:text_search].present?
        scope = matching_subjects(scope, filter_params[:text_search])
      end

      scope
    end

    def matching_subjects(scope, query)
      search_term = ActiveRecord::Base.sanitize_sql_like(query)

      scope.where(
        "subject_name ILIKE ?",
        "%#{search_term}%",
      )
    end

    def subject_selected_from_autocomplete
      return if filter_params[:subject_code].blank?
      return if filter_params[:text_search].blank?

      subject = Subject.find_by(
        subject_code: filter_params[:subject_code],
      )

      return unless subject&.subject_name == filter_params[:text_search]

      subject
    end

    def filter_params
      @filter_params ||= params.permit(
        :text_search,
        :subject_code,
        :page,
      )
    end

    def match_synonyms_text
      @match_synonyms_text ||= params.dig(:subject, :match_synonyms_text)
    end

    def synonyms
      return [] if match_synonyms_text.blank?

      match_synonyms_text.split(/[\r\n]+/)
                    .map(&:strip)
                    .reject(&:blank?)
    end
  end
end
