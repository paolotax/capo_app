module CaricamentoCapo
  module Parsers
    class Tab
      def initialize(path)
        @path = path
      end

      def call
        text = File.binread(@path).force_encoding("Windows-1252").encode("UTF-8")
        text.each_line.filter_map { |raw| parse_row(raw.chomp) }
      end

      private

      def parse_row(line)
        cols = line.split("\t")
        return nil if cols.size < 23

        alunni  = cols[4..8].map(&:to_i)
        sezioni = cols[15..19].map(&:to_i)
        return nil if (alunni + sezioni).all?(&:zero?)

        righe = (1..5).filter_map do |classe|
          idx = classe - 1
          next if alunni[idx].zero? && sezioni[idx].zero?
          { classe: classe, sezioni: sezioni[idx], alunni: alunni[idx] }
        end

        {
          materia_codice:  cols[0].to_i,
          editore_codice:  cols[1],
          anno:            cols[2],
          flag_a:          cols[3].to_s.strip,
          flag_b:          "",
          flag_d:          cols[14].to_s.strip,
          tipo_libro:      cols[10].to_s.strip,
          titolo:          cols[11],
          autore:          cols[12],
          editore:         cols[13],
          isbn:            cols[21],
          righe:           righe
        }
      end
    end
  end
end
