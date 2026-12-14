module PrerequisiteChecks
  Result = Struct.new(:criteria, :data_version, :latitude, :longitude, :zoom, keyword_init: true) do
    def status
      return "pass" if criteria.empty?

      criteria.map(&:status).max_by { |status| SEVERITY.fetch(status) }
    end

    # Only a definite "fail" stops the user. Warnings, unknown results
    # (outside the analysed area) and an unavailable data service still let
    # the user continue, because the check is guidance, not a permit.
    def allows_proposal?
      status != "fail"
    end
  end
end
