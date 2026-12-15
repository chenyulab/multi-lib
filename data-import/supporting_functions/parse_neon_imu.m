function sync_imu = parse_neon_imu(date, kidID, expID, agent)
    timestamps_col = 3;
    sampling_rate = 30; % for chunk info: frame to sec

    root = get_d_drive_kid_root(date,kidID, expID);
    if strcmp(agent,'child')
        agent_root = fullfile(root,'child_pupil');
        sync_offset = 0;
    elseif strcmp(agent,'parent')
        agent_root = fullfile(root,'parent_pupil');

        % parse imu offset
        sync_offset = dlmread(fullfile(root,'parent_sync_offset.txt'));
        % convert sync offset to nanoseconds
        sync_offset = sync_offset * 1000000000;
    end

    % read raw imu file
    raw_imu = readtable(fullfile(agent_root,'imu.csv'));
    imu_timestamps = raw_imu{:,timestamps_col};
    imu_data = raw_imu{:,timestamps_col+1:end};
    headers = raw_imu.Properties.VariableNames;
    headers = headers(timestamps_col:end);

    % get the start of recording from absolute world time
    worldtime = readtable(fullfile(agent_root,'world_timestamps.csv'));
    worldtime_start = worldtime{1,3}; % in nanoseconds

    % parse chunking info file
    chunk_info = dlmread(fullfile(root,'chunk_info.txt'));
    act_list = chunk_info(:,1);
    exp_list = chunk_info(:,2);
    onset_list = chunk_info(:,3);
    offset_list = chunk_info(:,4);

    
    % apply sync offset to modified worldtime
    imu_timestamps = (imu_timestamps - sync_offset - worldtime_start)/1000000000; % ns to s

    sync_imu = horzcat(imu_timestamps, imu_data);

    for i = 1:size(chunk_info,1)
        expID = exp_list(i);
        onset = onset_list(i) / sampling_rate; % convert frame to sec
        offset = offset_list(i) / sampling_rate; % convert frame to sec

        % perform chunking
        index = sync_imu(:,1) >= onset & sync_imu(:,1) <= offset;
        chunked_imu = sync_imu(index,:);
        chunked_imu(:,1) = (chunked_imu(:,1) - onset)*1000;
    
        chunked_imu_table = array2table(chunked_imu,'VariableNames',headers);
    
        % % if subject folder on chunk_data folder, save imu
        % % files to chunk_data folder
        % chunk_data_dir = fullfile(root, 'chunk_data',sprintf('%d*', expID));
        % if exist(chunk_data_dir, 'dir')
        %     dnames = dir(chunk_data_dir);
        %     foldernames = {dnames(:).name};
        %     subexp_folder_name = fullfile(root, 'chunk_data', foldernames{1});
        %     output_filename = fullfile(subexp_folder_name,sprintf('%s_imu.csv',agent));
        %     writetable(chunked_imu_table,output_filename);
        % end
        % 
        % if subject folder already exists on temp_backus, save imu
        % files to temp_backus as well
        temp_backus_dir = fullfile(get_temp_backus_root(),sprintf('experiment_%d',expID),'included',sprintf('__%d_%d',date,kidID),'supporting_files');
        if exist(temp_backus_dir, 'dir')
            temp_backus_output_filename = fullfile(temp_backus_dir,sprintf('%s_imu.csv',agent));
            writetable(chunked_imu_table,temp_backus_output_filename);
        end

        % if subject folder already exists on multi-work, save imu
        % files to temp_backus as well
        multi_work_dir = fullfile(get_multidir_root(),sprintf('experiment_%d',expID),'included',sprintf('__%d_%d',date,kidID),'supporting_files');
        if exist(multi_work_dir, 'dir')
            multi_work_output_filename = fullfile(multi_work_dir,sprintf('%s_imu.csv',agent));
            writetable(chunked_imu_table,multi_work_output_filename);
        end
    end
end