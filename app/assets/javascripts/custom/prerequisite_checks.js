// Prerequisite check page (/proposal_templates/:id/check).
//
// Shows the questions one after the other, following the same rules as
// PrerequisiteChecks::Questionnaire on the server, and lets the user mark
// the location on a map that shows the constraint areas.
//
// Independent of App.Map on purpose: this map has its own layers and only
// needs a single editable marker.
(function() {
  "use strict";

  var STYLES = {
    fail: { color: "#b5121b", fillColor: "#b5121b", fillOpacity: 0.3, weight: 1 },
    warn: { color: "#e09900", fillColor: "#e09900", fillOpacity: 0.3, weight: 1 },
    allowed: { color: "#2e7d32", fillColor: "#2e7d32", fillOpacity: 0.3, weight: 1 },
    coverage: { color: "#555555", fill: false, weight: 2, dashArray: "6 4" }
  };

  App.PrerequisiteCheck = {
    maps: [],

    initialize: function() {
      $("[data-prerequisite-check]").each(function() {
        App.PrerequisiteCheck.initializeForm($(this));
      });
    },

    destroy: function() {
      App.PrerequisiteCheck.maps.forEach(function(map) {
        map.off();
        map.remove();
      });
      App.PrerequisiteCheck.maps = [];
    },

    initializeForm: function($form) {
      $form.on("change", "input[type=radio]", function() {
        App.PrerequisiteCheck.invalidateResult($form);
        App.PrerequisiteCheck.updateSteps($form);
      });
      App.PrerequisiteCheck.updateSteps($form);
    },

    // A result belongs to the answers and location it was computed for:
    // once either changes, show the neutral list again (and with it no
    // "create proposal" link carrying the old location).
    invalidateResult: function($form) {
      $form.find("[data-check-result]").remove();
      $form.find("[data-check-pending]").prop("hidden", false);
    },

    updateSteps: function($form) {
      var answers = {};
      var stopped = false;
      var blocked = false;
      var visibleQuestions = {};

      $form.find("[data-question-id]").each(function() {
        var $question = $(this);
        var showIf = $question.data("show-if") || {};
        var visible = !stopped && Object.keys(showIf).every(function(id) {
          return answers[id] === showIf[id];
        });
        var answer;

        App.PrerequisiteCheck.toggle($question, visible);
        $question.find("[data-blocked-message]").prop("hidden", true);
        $question.find("[data-warning-message]").prop("hidden", true);

        if (!visible) {
          return;
        }

        visibleQuestions[$question.data("question-id")] = true;

        answer = $question.find("input[type=radio]:checked").val();
        if (answer === undefined) {
          stopped = true;
          return;
        }

        answers[$question.data("question-id")] = answer;

        // A warning answer shows its hint; the questions go on.
        if (answer === String($question.data("warning-answer"))) {
          $question.find("[data-warning-message]").prop("hidden", false);
        }

        if (answer === String($question.data("blocking-answer"))) {
          $question.find("[data-blocked-message]").prop("hidden", false);
          stopped = true;
          blocked = true;
        }
      });

      $form.find("[data-pending-question]").each(function() {
        $(this).prop("hidden", !visibleQuestions[$(this).data("pending-question")]);
      });

      var $finalStep = $form.find("[data-final-step]");
      var showFinalStep = !stopped && !blocked;

      $finalStep.prop("hidden", !showFinalStep);

      if (showFinalStep) {
        $finalStep.find("[data-prerequisite-check-map]").each(function() {
          App.PrerequisiteCheck.initializeMap($(this), $form);
        });
        App.PrerequisiteCheck.updateSubmit($form);
      }
    },

    toggle: function($element, visible) {
      $element.prop("hidden", !visible);
      $element.find("input").prop("disabled", !visible);
    },

    updateSubmit: function($form) {
      var hasLocation = !$form.data("requires-location") ||
        $form.find("[data-location-input=latitude]").val() !== "";

      $form.find("[data-submit-check]").prop("disabled", !hasLocation);
    },

    initializeMap: function($element, $form) {
      var existing = $element.data("leaflet-map");
      if (existing) {
        existing.invalidateSize();
        return;
      }

      var map = L.map($element[0]).setView(
        [$element.data("center-latitude"), $element.data("center-longitude")],
        $element.data("zoom")
      );
      var marker = null;
      var $latitude = $form.find("[data-location-input=latitude]");
      var $longitude = $form.find("[data-location-input=longitude]");
      var $zoom = $form.find("[data-location-input=zoom]");

      var updateInputs = function() {
        var position = marker.getLatLng();
        $latitude.val(position.lat.toFixed(6));
        $longitude.val(position.lng.toFixed(6));
        $zoom.val(map.getZoom());
        App.PrerequisiteCheck.updateSubmit($form);
      };

      var placeMarker = function(latlng) {
        if (marker) {
          marker.setLatLng(latlng);
        } else {
          marker = L.marker(latlng, {
            draggable: true,
            icon: L.divIcon({
              className: "map-marker",
              iconSize: [30, 30],
              iconAnchor: [15, 40],
              html: '<div class="map-icon"></div>'
            })
          }).addTo(map);
          marker.on("dragend", function() {
            App.PrerequisiteCheck.invalidateResult($form);
            updateInputs();
          });
        }
        updateInputs();
      };

      L.tileLayer($element.data("tiles-provider"), {
        attribution: $element.data("tiles-provider-attribution")
      }).addTo(map);

      App.PrerequisiteCheck.addLayers(map, $element.data("layers") || {});

      if ($latitude.val() && $longitude.val()) {
        placeMarker(L.latLng($latitude.val(), $longitude.val()));
      }

      map.on("click", function(event) {
        App.PrerequisiteCheck.invalidateResult($form);
        placeMarker(event.latlng);
      });
      map.on("zoomend", function() {
        if (marker) {
          $zoom.val(map.getZoom());
        }
      });

      $element.data("leaflet-map", map);
      App.PrerequisiteCheck.maps.push(map);
    },

    // Constraint areas are not interactive, so clicks inside them still
    // place the marker.
    addLayers: function(map, layers) {
      // Same rules as PrerequisiteChecks::Runner#normalize_status: areas of
      // "require" criteria are allowed areas unless they say otherwise.
      var required = layers.required_criteria || [];
      var styleFor = function(feature) {
        var status = feature.properties.status;
        var allowed = status === undefined || status === null || status === "" || status === "pass";

        if (status === "fail") {
          return STYLES.fail;
        } else if (allowed && required.indexOf(feature.properties.criterion_id) !== -1) {
          return STYLES.allowed;
        } else {
          return STYLES.warn;
        }
      };

      if (layers.type === "geojson") {
        if (layers.coverage) {
          L.geoJSON(layers.coverage, { style: STYLES.coverage, interactive: false }).addTo(map);
        }
        L.geoJSON(layers.constraints, { style: styleFor, interactive: false }).addTo(map);
      } else if (layers.type === "arcgis" && L.esri) {
        var apiKeyMeta = document.querySelector("meta[name='arcgis_api_key']");
        var token = apiKeyMeta ? apiKeyMeta.content : null;

        if (layers.coverage_url) {
          L.esri.featureLayer({
            url: layers.coverage_url,
            token: token,
            style: function() {
              return STYLES.coverage;
            },
            interactive: false
          }).addTo(map);
        }
        L.esri.featureLayer({
          url: layers.constraints_url, token: token, style: styleFor, interactive: false
        }).addTo(map);
      }
    }
  };
}).call(this);
