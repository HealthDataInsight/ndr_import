require 'test_helper'
require 'ndr_import/file/seven_zip'

module NdrImport
  module File
    # 7zip file handler tests
    class SevenZipTestTest < ActiveSupport::TestCase
      def setup
        @home = SafePath.new('test_space_rw')
        @permanent_test_files = SafePath.new('permanent_test_files')
      end

      test 'should reject non SafePath arguments' do
        file_path = @home.join('imaginary.7z')

        assert_raises ArgumentError do
          NdrImport::File::SevenZip.new(file_path.to_s, nil, 'unzip_path' => @home.to_s)
        end

        assert_raises ArgumentError do
          NdrImport::File::SevenZip.new(file_path.to_s, nil, 'unzip_path' => @home)
        end

        assert_raises ArgumentError do
          NdrImport::File::SevenZip.new(file_path, nil, 'unzip_path' => @home.to_s)
        end
      end

      test 'should read 7zip file with correct password' do
        options = { 'password' => 'FortuneCookie', 'unzip_path' => @home }
        file_path = @permanent_test_files.join('normal.7z')

        handler = NdrImport::File::SevenZip.new(file_path, nil, options)
        handler.files.all? do |filename|
          assert_instance_of SafePath, filename
        end
        files = handler.files.to_a
        assert_equal 'normal_pipe.csv', ::File.basename(files[0])
        assert_equal 'normal_thorn.csv', ::File.basename(files[1])
        assert ::File.file?(files[0].to_s), "expected #{files[0]} to be a file, not a directory"
        assert ::File.file?(files[1].to_s), "expected #{files[1]} to be a file, not a directory"
        pipe_content = "A|B|C|D|E|F|G|H|I|J|K|L|M|N|O|P|Q|R|S|T|U|V|W|X|Y|Z\n" \
                       "1|1|1|1|1|1|1|1|1|1|1|1|1|1|1|1|1|1|1|1|1|1|1|1|1|1\n" \
                       "2|2|2|2|2|2|2|2|2|2|2|2|2|2|2|2|2|2|2|2|2|2|2|2|2|2\n"
        thorn_content = pipe_content.tr('|', [0xFE].pack('C'))

        assert_equal pipe_content, ::File.read(files[0].to_s)
        assert_equal thorn_content.b, ::File.read(files[1].to_s).b

        exception = assert_raises RuntimeError do
          handler.tables
        end
        assert_equal 'SevenZip#tables should never be called', exception.message
      end

      test 'should not read 7zip file with incorrect password' do
        options = { 'password' => 'WrongPassword', 'unzip_path' => @home }
        file_path = @permanent_test_files.join('normal.7z')

        handler = NdrImport::File::SevenZip.new(file_path, nil, options)

        assert_raises SevenZipRuby::InvalidArchive do
          handler.files.to_a
        end
      end

      # path_traversal.7z holds a single entry named "../../unsafe.txt"
      test 'should not write 7zip entries outside the unzip_path' do
        unzip_path = @home.join('unzip')
        unsafe_file = @home.join('unsafe.txt')
        file_path = @permanent_test_files.join('path_traversal.7z')

        handler = NdrImport::File::SevenZip.new(file_path, nil, 'unzip_path' => unzip_path)
        assert_raises(SecurityError) { handler.files.to_a }

        refute ::File.exist?(unsafe_file.to_s), "7zip entry escaped unzip_path to #{unsafe_file}"
      end

      # sibling_traversal.7z holds a single entry named "../120000000evil/unsafe.txt", which
      # SafePath's prefix match accepts when extracting at 12:00:00.000 (into unzip/120000000)
      test 'should not write 7zip entries into a sibling of the extraction folder' do
        unzip_path = @home.join('unzip')
        unsafe_file = unzip_path.join('120000000evil/unsafe.txt')
        file_path = @permanent_test_files.join('sibling_traversal.7z')

        travel_to Time.current.change(hour: 12, min: 0, sec: 0, usec: 0) do
          handler = NdrImport::File::SevenZip.new(file_path, nil, 'unzip_path' => unzip_path)
          assert_raises(SecurityError) { handler.files.to_a }
        end

        refute ::File.exist?(unsafe_file.to_s), "7zip entry escaped the extraction folder to #{unsafe_file}"
      end

      test 'should not write 7zip entries with absolute paths' do
        unsafe_file = @home.join('unsafe_absolute.txt')
        file_path = @home.join('absolute.7z')
        ::File.open(file_path.to_s, 'wb') do |file|
          SevenZipRuby::Writer.open(file) do |szw|
            # add_data refuses absolute names, but the 7z format (and a hostile archive) doesn't
            szw.send(:add_item, SevenZipRuby::UpdateInfo.buffer(unsafe_file.to_s, "unsafe\n", {}))
          end
        end

        handler = NdrImport::File::SevenZip.new(file_path, nil, 'unzip_path' => @home.join('unzip'))
        assert_raises(SecurityError) { handler.files.to_a }

        refute ::File.exist?(unsafe_file.to_s), "7zip entry escaped unzip_path to #{unsafe_file}"
      end

      test 'should reject a read-only unzip_path' do
        file_path = @permanent_test_files.join('normal.7z')

        assert_raises SecurityError do
          NdrImport::File::SevenZip.new(file_path, nil, 'unzip_path' => SafePath.new('test_space_r'))
        end
      end
    end
  end
end
