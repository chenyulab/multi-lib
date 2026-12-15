function sync_blinks = parse_neon_blinks(date, kidID, expID, agent)
    % Reads the Neon blinks.csv for one agent, syncs it to the world video,
    % chunks it by chunk_info.txt, and writes <agent>_blinks.csv
    % (onset, offset in ms from chunk start; duration in ms) to
    % supporting_files on temp_backus & multiwork (if the subject folder exists)
    %
    % Returns the synced, unchunked blinks [onset_s offset_s duration_ms],
    % or [] if the session has no blinks.csv/is empty (warns, writes nothing)
    %
    % Example: parse_neon_blinks(20260802, 10144, 310, 'child')
    %
    % Author: Ashley Nguyen

    root = get_d_drive_kid_root(date,kidID, expID);
    if strcmp(agent,'child')
        agent_root = fullfile(root,'child_pupil');
        sync_offset = 0;
    elseif strcmp(agent,'parent')
        agent_root = fullfile(root,'parent_pupil');

        % parse blinks offset
        sync_offset = dlmread(fullfile(root,'parent_sync_offset.txt'));
        % convert sync offset to nanoseconds
        sync_offset = sync_offset * 1000000000;
    else
        error('parse_neon_blinks: agent must be ''child'' or ''parent'', got ''%s''', agent);
    end

    % read raw blinks file
    % columns: section id, recording id, blink id, start timestamp [ns],
    % end timestamp [ns], duration [ms]
    % older exports have no blinks.csv; skip instead of stopping parse_neon
    sync_blinks = [];
    blinks_file = fullfile(agent_root,'blinks.csv');
    if ~exist(blinks_file, 'file')
        warning('parse_neon_blinks: no blinks.csv for __%d_%d %s, skipping', date, kidID, agent);
        return
    end
    raw_blinks = readtable(blinks_file);
    if height(raw_blinks) == 0 || width(raw_blinks) < 6
        warning('parse_neon_blinks: blinks.csv is empty for __%d_%d %s, skipping', date, kidID, agent);
        return
    end
    blinks_onset = raw_blinks{:,4};
    blinks_offset = raw_blinks{:,5};
    blinks_duration = raw_blinks{:,6};

    % get the start of recording from absolute world time
    worldtime = readtable(fullfile(agent_root,'world_timestamps.csv'));
    worldtime_start = worldtime{1,3}; % in nanoseconds

    % parse chunking info file
    chunk_info = dlmread(fullfile(root,'chunk_info.txt'));
    exp_list = chunk_info(:,2);
    onset_list = chunk_info(:,3);
    offset_list = chunk_info(:,4);


    % apply sync offset to modified worldtime
    blinks_onset = (blinks_onset - sync_offset - worldtime_start)/1000000000;
    blinks_offset = (blinks_offset - sync_offset - worldtime_start)/1000000000;


    sync_blinks = horzcat(blinks_onset, blinks_offset, blinks_duration);

    for i = 1:size(chunk_info,1)
        expID = exp_list(i);
        onset = onset_list(i) / 30; % convert frame to sec, 30 fps
        offset = offset_list(i) /30; % convert frame to sec, 30 fps

        % perform chunking
        index = sync_blinks(:,1) >= onset & sync_blinks(:,2) <= offset;
        chunked_blinks = sync_blinks(index,:);
        chunked_blinks(:,1:2) = (chunked_blinks(:,1:2) - onset)*1000;

        chunked_blinks_table = array2table(chunked_blinks,'VariableNames',{'onset','offset','duration'});

        % if subject folder already exists on temp_backus, save blinks
        % files to temp_backus as well
        temp_backus_dir = fullfile(get_temp_backus_root(),sprintf('experiment_%d',expID),'included',sprintf('__%d_%d',date,kidID),'supporting_files');
        if exist(temp_backus_dir, 'dir')
            temp_backus_output_filename = fullfile(temp_backus_dir,sprintf('%s_blinks.csv',agent));
            writetable(chunked_blinks_table,temp_backus_output_filename);
        end

        % if subject folder already exists on multi-work, save blinks
        % files to multi-work as well
        multi_work_dir = fullfile(get_multidir_root(),sprintf('experiment_%d',expID),'included',sprintf('__%d_%d',date,kidID),'supporting_files');
        if exist(multi_work_dir, 'dir')
            multi_work_output_filename = fullfile(multi_work_dir,sprintf('%s_blinks.csv',agent));
            writetable(chunked_blinks_table,multi_work_output_filename);
        end
    end
end
