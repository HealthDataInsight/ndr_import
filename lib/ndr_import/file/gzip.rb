require 'securerandom'
require 'zlib'
require 'ndr_support/safe_file'
require_relative 'registry'

module NdrImport
  # This is one of a collection of file handlers that deal with individual formats of data.
  # They can be instantiated directly or via the factory method Registry.tables
  module File
    # This class is a gzip file handler that returns tables from the decompressed file. It also
    # handles bgzip files (e.g. .vcf.gz), which are a series of gzip members.
    class Gzip < Base
      def initialize(filename, format, options = {})
        super
        @unzip_path = options['unzip_path']

        validate_unzip_path_is_safe!
      end

      def files(&block)
        fail 'Not allowed in external environment' if defined?(::Rails) && ::Rails.env.external?

        return enum_for(:files) unless block

        destination = unique_destination
        FileUtils.mkdir_p(SafeFile.safepath_to_string(destination))

        # e.g. sample.vcf.gz is decompressed to sample.vcf
        basename = ::File.basename(SafeFile.safepath_to_string(@filename), '.gz')
        decompressed_filename = destination.join(basename)
        decompress(decompressed_filename)

        Registry.files(decompressed_filename, @options).each(&block)
      end

      # Gzip files produce files, never tables.
      def tables
        fail 'Gzip#tables should never be called'
      end

      private

      # A new folder to decompress into. The time alone isn't unique: two decompressions in the
      # same millisecond (e.g. consecutive tests, or two imports) would share a folder and collide.
      def unique_destination
        @unzip_path.join("#{Time.current.strftime('%H%M%S%L')}_#{SecureRandom.hex(4)}")
      end

      # zcat reads every gzip member. GzipReader#read stops after the first, which would silently
      # read only the first block of a bgzip file.
      def decompress(decompressed_filename)
        ::File.open(SafeFile.safepath_to_string(@filename), 'rb') do |input|
          ::File.open(SafeFile.safepath_to_string(decompressed_filename), 'wb') do |output|
            Zlib::GzipReader.zcat(input) { |chunk| output.write(chunk) }
          end
        end
      end

      def validate_unzip_path_is_safe!
        SafeFile.safepath_to_string(@unzip_path)
      end
    end

    Registry.register(Gzip, 'gz')
  end
end
