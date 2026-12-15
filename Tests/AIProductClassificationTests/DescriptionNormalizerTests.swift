import AIProductClassification
import Testing

@Test func html() {
  let html = """
    <p><b>NUMER KOLORU: 04 grey whisper / szary marmur</b></p>
    <p title=">">SŁOWNY OPIS KOLORU:&nbsp; jasny   szary<br/>żółty &amp; bia&#322;y</p>
    <script>ignored()</script><img src="https://example.org"><style>a{}</style>
    """
  #expect(
    DescriptionNormalizer.normalize(html)
      == "NUMER KOLORU: 04 grey whisper / szary marmur\nSŁOWNY OPIS KOLORU: jasny szary\nżółty & biały"
  )
  #expect(
    DescriptionNormalizer.normalize(" &Lstrok;&#xF3;dź &lt;b&gt; &amp;lt; &unknown; ")
      == "Łódź <b> &lt; &unknown;")
  #expect(DescriptionNormalizer.normalize("za<b>żółć</b>   gęślą\tjaźń") == "zażółć gęślą jaźń")
}
