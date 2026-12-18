function make_neon_eye_roi(subIDs)
% Author: Ashley Nguyen
% This function generates two new eye ROI variables for Neon subjects, one unsmoothed (derived from raw
% annotations) and the other smoothed (to match CORE). Both get cevent and cstream versions
%   cevent_eye_roi_fixation_<agent>: one row per coded fixation, no smoothing
%   cevent_eye_roi_<agent>: replaces the old Neon eye ROI. Back-to-back same-object looks are merged when
%   only one saccade is between them, or when the gap is 4 frames or shorter (same as the Neon smoothing rule),
%   however many saccades are in it
% Note: this overwrites cevent/cstream_eye_roi, so archive the old ones first
% A subject/agent is skipped if its coding doesn't rebuild the current eye
% ROI, if it has no saccades, or saccades don't line up with the coded looks
% Takes subject IDs or experiment IDs, e.g. make_neon_eye_roi(35144) or make_neon_eye_roi(351)

    subIDs = cIDs(subIDs); 
    agents = {'child', 'parent'};

    for s = 1:numel(subIDs)
        subID = subIDs(s);
        try % if anything errors for this subject, warn and move on to the next one
            root = get_subject_dir(subID);

            % same time offset, label mapping and time span as convert_datavyu_label
            range = fileread(fullfile(root, 'supporting_files', 'extract_range.txt'));
            time_offset = str2double(regexp(range, '\d+', 'match', 'once')) / 30;
            map_file = fullfile(get_multidir_root(), sprintf('experiment_%d', sub2exp(subID)), 'mapping_file1.xlsx');
            mapping = readtable(map_file, 'ReadVariableNames', false);
            rate = get_rate(subID);
            trial_times = get_trial_times(subID);

            coding = readtable(fullfile(root, 'supporting_files', 'Datavyu summary coding file.csv'), 'VariableNamingRule', 'preserve');
            coding.Properties.VariableNames = lower(coding.Properties.VariableNames); % some files say child_ROI instead of child_roi

            for a = 1:2
                agent = agents{a};
                if ~ismember([agent '_roi.onset'], coding.Properties.VariableNames), continue; end 

                % variable 1: raw coded fixations (unsmoothed)
                onset = coding.([agent '_roi.onset']);
                offset = coding.([agent '_roi.offset']);
                label = string(coding.([agent '_roi.roi']));
                keep = ~isnan(onset);
                [~, idx] = ismember(label(keep), string(mapping{:,1}));
                fixation = [onset(keep)/1000 - time_offset + 30, offset(keep)/1000 - time_offset + 30, mapping{idx,2}];

                % sanity check: take the rebuilt fixations and apply the Neon 4-frame smoothing rule
                % If the result does not match existing Neon eye ROI, the subject is skipped.
                % Some older subjects' eye ROI is 1 frame off from the raw coding, so allow up to 1 frame
                % and save the new variables with that same shift so they line up with the old eye ROI
                current = get_variable(subID, ['cevent_eye_roi_' agent]);
                check = cevent_merge_segments(fixation, 4/30, unique(fixation(:,3))');
                if ~isequal(size(check), size(current)) && has_variable(subID, ['cevent_eye_roi_fixation_' agent])
                    check = fixation;
                    current = get_variable(subID, ['cevent_eye_roi_fixation_' agent]);
                end
                shift = 0;
                if isequal(size(check), size(current)), shift = round((current(1,1) - check(1,1)) * 30) / 30; end
                if ~isequal(size(check), size(current)) || abs(shift) > 1.5/30 || max(max(abs(check + [shift shift 0] - current))) > 1e-6
                    warning('%d %s: the rebuilt fixations do not match cevent_eye_roi, skipping', subID, agent);
                    continue
                end

                % variable 2: smoothed
                if ~has_variable(subID, ['cevent1_eye_saccades_angle_' agent])
                    warning('%d %s: no saccade variable, skipping', subID, agent);
                    continue
                end
                saccades = get_variable(subID, ['cevent1_eye_saccades_angle_' agent]);
                sacc_mid = mean(saccades(:,1:2), 2); % midpoint, since Datavyu rounds times to the ms

                % alignment check: saccades should fall between coded looks, not inside them
                % If they don't, the saccade and coding clocks are off, so skip
                in_span = sacc_mid > fixation(1,1) & sacc_mid < fixation(end,2);
                in_look = any(sacc_mid' > fixation(:,1) + 0.005 & sacc_mid' < fixation(:,2) - 0.005, 1)';
                pct_inside = 100 * mean(in_look(in_span));
                if ~(pct_inside <= 5) % also catches NaN when no saccades fall within the coded looks at all
                    warning('%d %s: %.0f%% of saccades fall inside coded looks (should be ~0%%; NaN = none in the coded period), skipping', subID, agent, pct_inside);
                    continue
                end

                % Every time two looks in a row are on the same object, count how many saccades happened in the gap between them
                smoothed = fixation(1,:);
                for j = 2:size(fixation, 1)
                    n_sacc = sum(sacc_mid >= smoothed(end,2) & sacc_mid <= fixation(j,1));
                    short_gap = fixation(j,1) - smoothed(end,2) <= 4/30; % Neon 4-frame rule
                    if fixation(j,3) == smoothed(end,3) && (n_sacc == 1 || short_gap)
                        smoothed(end,2) = fixation(j,2);
                    else
                        smoothed(end+1,:) = fixation(j,:);
                    end
                end
                fixation = fixation + [shift shift 0];
                smoothed = smoothed + [shift shift 0];

                % save (cstream covers the same time span as convert_datavyu_label)
                to_cstream = @(cev) cevent2cstream(cev, trial_times(1,1), 1/rate, 0, trial_times(end,2));
                record_variable(subID, ['cevent_eye_roi_' agent], smoothed);
                record_variable(subID, ['cstream_eye_roi_' agent], to_cstream(smoothed));
                record_variable(subID, ['cevent_eye_roi_fixation_' agent], fixation);

                fprintf('%d %s: %d fixations, %d old eye roi, %d smoothed (%.1f%% saccades inside looks, %d frame shift)\n', ...
                    subID, agent, size(fixation,1), size(current,1), size(smoothed,1), pct_inside, round(shift*30));
            end
        catch err
            warning('%d: %s, skipping', subID, err.message);
        end
    end
end
