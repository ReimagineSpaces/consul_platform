Rails.application.configure do
  # Overwrite settings for the development environment or add your own
  # custom settings for this environment.
  config.hosts << "westeurope.azurecontainerapps.io"
  config.hosts << /.*\.westeurope\.azurecontainerapps\.io/

  config.active_storage.service = :azure
end
