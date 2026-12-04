# frozen_string_literal: true

module Support
  module Providers
    module History
      class Entry
        # One place to add a new history change type: audit key, which model it
        # belongs to, optional enum mapping, and whether creates are shown.
        CHANGE_TYPES = {
          provider_name: {
            key: "provider_name",
            auditable_type: "Provider",
          },
          provider_code: {
            key: "provider_code",
            auditable_type: "Provider",
          },
          course_name: {
            key: "name",
            auditable_type: "Course",
            course: true,
          },
          application_status: {
            key: "application_status",
            auditable_type: "Course",
            course: true,
            status: true,
            enum: -> { Course.application_statuses },
          },
          enrichment_status: {
            key: "status",
            auditable_type: "CourseEnrichment",
            course: true,
            status: true,
            enum: -> { CourseEnrichment.statuses },
            allow_create: true,
          },
        }.freeze

        # Colours match ApplicationDecorator status tags where the statuses overlap.
        STATUS_COLOURS = {
          "open" => "teal",
          "closed" => "purple",
          "draft" => "grey",
          "published" => "teal",
          "rolled_over" => "yellow",
          "withdrawn" => "red",
        }.freeze

        attr_reader :change_type, :old_value, :new_value, :created_at, :user, :user_id, :course, :audit_id, :zendesk_ticket

        def self.entries_for(audit:, courses_by_id:, zendesk_tickets_by_key: {})
          CHANGE_TYPES.filter_map do |change_type, definition|
            values = recorded_values(audit, definition)
            next if values.nil?

            old_value, new_value = values
            new(
              change_type:,
              old_value:,
              new_value:,
              created_at: audit.created_at,
              user: audit.user,
              user_id: audit.user_id,
              course: course_for(audit, courses_by_id),
              audit_id: audit.id,
              zendesk_ticket: zendesk_tickets_by_key[[audit.id, change_type.to_s]],
            )
          end
        end

        def self.records_change?(audit, change_type)
          definition = CHANGE_TYPES[change_type.to_s.to_sym]
          return false if definition.nil?

          recorded_values(audit, definition).present?
        end

        def self.recorded_values(audit, definition)
          return if audit.auditable_type != definition[:auditable_type]

          old_value, new_value = change_pair(audit, definition)
          return if old_value.nil? && new_value.nil?
          return if old_value == new_value
          return if old_value.nil? && !definition[:allow_create]

          [old_value, new_value]
        end
        private_class_method :recorded_values

        def self.change_pair(audit, definition)
          key = definition[:key]
          raw = audit.audited_changes[key] || audit.audited_changes[key.to_sym]
          return [nil, nil] if raw.nil?

          if raw.is_a?(Array)
            [normalize(definition, raw[0]), normalize(definition, raw[1])]
          else
            [nil, normalize(definition, raw)]
          end
        end
        private_class_method :change_pair

        def self.normalize(definition, value)
          return if value.nil?
          return value.to_s if definition[:enum].blank?

          normalize_enum(definition[:enum].call, value)
        end
        private_class_method :normalize

        def self.normalize_enum(enum_mapping, value)
          string_value = value.to_s
          return string_value if enum_mapping.key?(string_value)

          integer_value = integer_enum_value(value)
          return string_value if integer_value.nil?

          enum_mapping.key(integer_value)&.to_s || string_value
        end
        private_class_method :normalize_enum

        def self.integer_enum_value(value)
          return value if value.is_a?(Integer)
          return value.to_i if value.is_a?(String) && value.match?(/\A\d+\z/)

          nil
        end
        private_class_method :integer_enum_value

        def self.course_for(audit, courses_by_id)
          case audit.auditable_type
          when "Course"
            courses_by_id[audit.auditable_id]
          when "CourseEnrichment"
            courses_by_id[audit.associated_id]
          end
        end
        private_class_method :course_for

        def initialize(change_type:, old_value:, new_value:, created_at:, user:, user_id:, course:, audit_id:, zendesk_ticket: nil)
          @change_type = change_type
          @old_value = old_value
          @new_value = new_value
          @created_at = created_at
          @user = user
          @user_id = user_id
          @course = course
          @audit_id = audit_id
          @zendesk_ticket = zendesk_ticket
        end

        def course_change?
          CHANGE_TYPES.fetch(change_type).fetch(:course, false)
        end

        def status_change?
          CHANGE_TYPES.fetch(change_type).fetch(:status, false)
        end

        def admin?
          user&.admin?
        end

        def user_name
          return user.full_name if user&.full_name.present?
          return I18n.t("support.providers.history.index.deleted_user") if user_id.present?

          I18n.t("support.providers.history.index.system_user")
        end

        def formatted_time
          "#{created_at.to_fs(:govuk_date)} #{created_at.to_fs(:govuk_time)}"
        end

        def change_description
          [course_description_name, change_sentence].compact.join(" ")
        end

        def status_label(value)
          {
            text: I18n.t(
              "support.providers.history.status_labels.#{value}",
              default: value.to_s.humanize,
            ),
            colour: STATUS_COLOURS.fetch(value, "grey"),
          }
        end

      private

        def course_description_name
          course.name_and_code if course_change? && course.present?
        end

        def change_sentence
          return status_change_sentence if status_change?

          I18n.t(
            "support.providers.history.change.#{change_type}_html",
            old_value:,
            new_value:,
          )
        end

        def status_change_sentence
          scope = "support.providers.history.change"
          new_label = status_label(new_value)[:text]

          if old_value.nil?
            "#{I18n.t("#{scope}.#{change_type}_set")} #{new_label}"
          else
            "#{I18n.t("#{scope}.#{change_type}_changed_from")} #{status_label(old_value)[:text]} #{I18n.t("#{scope}.status_changed_to")} #{new_label}"
          end
        end
      end
    end
  end
end
