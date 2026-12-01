require 'test_helper'
require 'ndr_import/file/gzip'
require 'zlib'

module NdrImport
  module File
    # Gzip file handler tests
    class GzipTest < ActiveSupport::TestCase
      def setup
        @home = SafePath.new('test_space_rw')
      end

      def teardown
        FileUtils.rm_f(SafeFile.safepath_to_string(@home.join('gzipped.csv.gz')))
      end

      test 'should reject non SafePath arguments' do
        file_path = @home.join('imaginary.csv.gz')

        assert_raises ArgumentError do
          NdrImport::File::Gzip.new(file_path.to_s, nil, 'unzip_path' => @home.to_s)
        end

        assert_raises ArgumentError do
          NdrImport::File::Gzip.new(file_path.to_s, nil, 'unzip_path' => @home)
        end

        assert_raises ArgumentError do
          NdrImport::File::Gzip.new(file_path, nil, 'unzip_path' => @home.to_s)
        end
      end

      test 'should reject a read-only unzip_path' do
        assert_raises SecurityError do
          NdrImport::File::Gzip.new(@home.join('imaginary.csv.gz'), nil,
                                    'unzip_path' => SafePath.new('test_space_r'))
        end
      end

      test 'should read table correctly' do
        file_path = write_gzip_file("a,b\n1,2\n")

        handler   = NdrImport::File::Gzip.new(file_path, nil, 'unzip_path' => @home)
        filenames = handler.files.to_a

        assert_equal 1, filenames.length
        assert_instance_of SafePath, filenames.first
        assert_equal 'gzipped.csv', ::File.basename(filenames.first)
        assert_equal "a,b\n1,2\n", read(filenames.first)

        exception = assert_raises RuntimeError do
          handler.tables
        end
        assert_equal 'Gzip#tables should never be called', exception.message
      end

      # bgzip files (e.g. .vcf.gz) are a series of gzip members, all of which must be read
      test 'should read every member of a multi-member (bgzip) file' do
        file_path = write_gzip_file("a,b\n1,2\n", "3,4\n")

        filenames = NdrImport::File::Gzip.new(file_path, nil, 'unzip_path' => @home).files.to_a

        assert_equal "a,b\n1,2\n3,4\n", read(filenames.first)
      end

      test 'should decompress the same file twice into separate folders' do
        file_path = write_gzip_file("a,b\n1,2\n")
        handler   = NdrImport::File::Gzip.new(file_path, nil, 'unzip_path' => @home)

        first  = handler.files.to_a
        second = handler.files.to_a

        refute_equal ::File.dirname(first.first), ::File.dirname(second.first)
      end

      private

      # Writes test_space_rw/gzipped.csv.gz, compressing each string as its own gzip member
      def write_gzip_file(*members)
        file_path  = @home.join('gzipped.csv.gz')
        compressed = members.map { |member| Zlib.gzip(member) }.join
        ::File.binwrite(SafeFile.safepath_to_string(file_path), compressed)
        file_path
      end

      def read(safe_path)
        ::File.read(SafeFile.safepath_to_string(safe_path))
      end
    end
  end
end
