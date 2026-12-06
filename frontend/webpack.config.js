// 画面のファイルをまとめる設定（D-1、D-7 1-4）
const path = require('path')
const webpack = require('webpack')
const { VueLoaderPlugin } = require('vue-loader')
const HtmlWebpackPlugin = require('html-webpack-plugin')

module.exports = (_env, argv) => ({
  entry: './src/main.ts',
  output: {
    // 完成した画面のファイルは backend/public/ に出す（D-7 1-4）
    path: path.resolve(__dirname, '../backend/public'),
    filename: 'assets/[name].[contenthash].js',
    // 開いたときに読み込む画面のファイル（分割読み込み：D-7 1-4）
    chunkFilename: 'assets/[name].[contenthash].js',
    publicPath: '/',
    // build のたびに、前の build で出た古いファイルを消す。robots.txt は Rails 側のファイルなので残す
    clean: { keep: /^robots\.txt$/ },
  },
  resolve: {
    extensions: ['.ts', '.js', '.vue'],
    alias: { '@': path.resolve(__dirname, 'src') },
  },
  module: {
    rules: [
      { test: /\.vue$/, loader: 'vue-loader' },
      {
        test: /\.ts$/,
        loader: 'ts-loader',
        // 型のチェックは vue-tsc で別に行い、ここでは速さを優先する
        options: { appendTsSuffixTo: [/\.vue$/], transpileOnly: true },
      },
      { test: /\.css$/, use: ['style-loader', 'css-loader'] },
    ],
  },
  plugins: [
    new VueLoaderPlugin(),
    new HtmlWebpackPlugin({ template: './public/index.html' }),
    new webpack.DefinePlugin({
      __VUE_OPTIONS_API__: 'true',
      __VUE_PROD_DEVTOOLS__: 'false',
      __VUE_PROD_HYDRATION_MISMATCH_DETAILS__: 'false',
    }),
  ],
  devServer: {
    // スマホからも開けるように、家の Wi-Fi の中に公開する（D-2）
    host: '0.0.0.0',
    // 8080 はほかのアプリと重なりやすいので 8081 にする
    port: 8081,
    allowedHosts: 'all',
    // 画面の途中の住所を直接開いても表示できるようにする（D-7 1-4）
    historyApiFallback: true,
    // /api/ で始まる依頼は、Rails（3000 番）に取り次ぐ（D-2「開発中だけの構成」）
    // 住所の名前（Host）は付け替えない。Rails が「このアプリの画面から来た依頼か」を確かめるため
    proxy: [{ context: ['/api'], target: 'http://localhost:3000' }],
  },
  devtool: argv.mode === 'production' ? false : 'eval-source-map',
})
