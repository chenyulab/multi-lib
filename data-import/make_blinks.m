%%%
% Author: Ashley Nguyen
% this function reads <agent>_blinks.csv from the subject's supporting_files
% folder (made by parse_neon_blinks), converts it to system time based on
% extract_range.txt, and saves cevent_eye_blinks_<agent>
% ([onset offset 1], in seconds) to the derived folder in multiwork

% Subjects with no <agent>_blinks.csv are skipped with a warning

% grey_screen_offset: same list as make_saccades, for subjects with the
% grey screen issue

% Example: make_blinks(31040,'child')

function cevent_mtr = make_blinks(subID,agent)

    %% check if the subjects contains grey screen
    % grey screen issue subjects' data
    grey_screen_subject = [35131,35130,35132,35134,35135,35136,35137,35138,35141,35111,...
    35328,35330,35332,35333,35334,35335,35337,35341,36126,36132,36133,36140 ...
    36228,36230,36232,36236,36240,36332,36333,36340 ...
    36428,36430,36432,36433,36435,36436,36440];
    grey_screen_child = [2261.4,2384.7,1657,2139.407,1677.697,2530.64,1701.31,2896.58,...
    0,0,707.36,1657,2759.73,1677.697,2530.64,1701.31,2357.044,-113.8,0,2139.41,1677.7,0 ...
    707.36,1657,2139.41,2896.58,0,2139.41,1677.7,0 ...
    707.36,1657,2139.41,1677.7,1701.31,2896.58,0];
    grey_screen_parent = [2944.046,1039.138,2895.587,2259.588,1879.582,2084.99,912.882,...
    0,31.9,200,2498,2895.587,2259.588,1879.582,2084.99,912.882,1185.83,31.9,40.013,2259.588,1879.582,0 ...
    2498,2895.587,2259.588,4318.5,2198.345,2259.588,1879.582,2198.345 ...
    2498,2895.587,2259.588,1879.582,912.882,0,2198.345];

    idx = find(subID == grey_screen_subject);

    if isempty(idx)
        grey_screen_offset = 0;
    elseif strcmp(agent,'child')
        grey_screen_offset = grey_screen_child(idx);
    elseif strcmp(agent,'parent')
        grey_screen_offset = grey_screen_parent(idx);
    end

    %% reading blinks file and generate variables
    % system start time
    system_start = 30;

    % get blinks input_filename from supporting file folder of each subject
    root = get_subject_dir(subID);
    input_filename = fullfile(root,'supporting_files',sprintf('%s_blinks.csv',agent));

    % sessions without a Neon blinks export have no blinks csv, so they are
    % skipped 
    cevent_mtr = [];
    if ~exist(input_filename, 'file')
        warning('make_blinks: no %s_blinks.csv for %d, skipping', agent, subID);
        return
    end

    % get the time offset based on the first onset in extract range
    input_range_filename = fullfile(root,'supporting_files','extract_range.txt');
    rangeID = fopen(input_range_filename, 'r');
    range_onset = fgetl(rangeID);
    range_onset = str2double(range_onset(2:end-1));
    fclose(rangeID);
    time_offset = range_onset/30;

    % read blinks file
    data = readtable(input_filename);

    % get rid of trailing NaN rows
    keep = ~isnan(data.onset) & ~isnan(data.offset);
    onset = data.onset(keep);
    offset = data.offset(keep);

    % convert ms from chunk start to system time
    new_onset = onset/1000 - time_offset + system_start - grey_screen_offset/1000;
    new_offset = offset/1000 - time_offset + system_start - grey_screen_offset/1000;

    %% Save variables in derived folder 
    % blinks have one category (1)
    cevent_mtr = [new_onset new_offset ones(size(new_onset))];
    var_name = sprintf('cevent_eye_blinks_%s',agent);

    record_additional_variable(subID,var_name,cevent_mtr);
end
