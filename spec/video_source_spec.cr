require "./spec_helper"
require "file_utils"

private alias Video = PNGGIF::VideoSource

# Yields a scratch directory, provided ffmpeg and ffprobe are installed.
private def with_ffmpeg(&)
  pending! "ffmpeg not installed" unless Process.find_executable("ffmpeg") && Process.find_executable("ffprobe")
  dir = File.tempname("pnggif")
  Dir.mkdir dir
  begin
    yield dir
  ensure
    FileUtils.rm_rf dir
  end
end

private def ffmpeg(*args : String) : Nil
  status = Process.run("ffmpeg", {"-v", "error", "-y"}.to_a + args.to_a)
  raise "ffmpeg failed" unless status.success?
end

# Writes a *seconds* long 64x32 video at 10 fps.
private def make_video(path : String, seconds = "0.3", filter = "null") : Nil
  ffmpeg "-f", "lavfi", "-i", "testsrc=s=64x32:r=10:d=#{seconds}", "-vf", filter, "-c:v", "mpeg4", "file:#{path}"
end

describe PNGGIF::VideoSource do
  it "decodes a video eagerly and as a stream" do
    with_ffmpeg do |dir|
      make_video "#{dir}/a.mp4"
      png = Video.decode("#{dir}/a.mp4").should_not be_nil
      {png.width, png.height, png.frames.try(&.size)}.should eq({64, 32, 3})
      stream = Video::Stream.open("#{dir}/a.mp4").should_not be_nil
      stream.next_frame.should eq png.bmp
      stream.close
    end
  end

  it "keeps the displayed proportions of rotated and anamorphic videos" do
    with_ffmpeg do |dir|
      make_video "#{dir}/a.mp4"
      ffmpeg "-display_rotation", "90", "-i", "#{dir}/a.mp4", "-c", "copy", "#{dir}/rotated.mp4"
      png = Video.decode("#{dir}/rotated.mp4").should_not be_nil
      {png.width, png.height}.should eq({32, 64})

      make_video "#{dir}/wide.mp4", filter: "setsar=2/1"
      png = Video.decode("#{dir}/wide.mp4").should_not be_nil
      {png.width, png.height}.should eq({128, 32})
    end
  end

  it "estimates the length of a Matroska file, which has no per-stream one" do
    with_ffmpeg do |dir|
      make_video "#{dir}/a.mkv", "2"
      Video.estimate_frames("#{dir}/a.mkv").should eq 20
      Video.mode("#{dir}/a.mkv", max_frames: 10).stream?.should be_true
      Video.mode("#{dir}/a.mkv", max_frames: 30).eager?.should be_true
    end
  end

  it "opens local files whose names look like a protocol or an option" do
    with_ffmpeg do |dir|
      Dir.cd(dir) do
        {"12:30.mp4", "-a.mp4"}.each do |name|
          make_video name
          Video.decode(name).should_not be_nil
        end
      end
    end
  end

  it "decodes the same stream it measured when there are several" do
    with_ffmpeg do |dir|
      ffmpeg "-f", "lavfi", "-i", "color=red:s=32x32:r=5:d=0.4", "-f", "lavfi", "-i", "color=blue:s=128x64:r=5:d=0.4",
        "-map", "0", "-map", "1", "-c:v", "mpeg4", "#{dir}/two.mkv"
      png = Video.decode("#{dir}/two.mkv").should_not be_nil
      {png.width, png.height}.should eq({32, 32})
      png.bmp[5][5].r.should be > 200
      png.bmp[5][5].b.should be < 50
    end
  end
end
